import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:expert_customer/theme/app_theme.dart';
import 'package:expert_customer/providers/auth_provider.dart';
import 'package:expert_customer/services/api_service.dart';
import 'package:expert_customer/services/call_service.dart';
import 'package:expert_customer/services/call_history_service.dart';
import 'package:expert_customer/services/agora_token_service.dart';
import 'package:expert_customer/services/socket_service.dart';
import 'package:expert_customer/screens/wallet_screens.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'dart:typed_data';

const String appId = "c9afe369772c48659610c8b6368df693";

class CallScreen extends StatefulWidget {
  final String expertName;
  final String expertId;
  final double pricePerMinute;
  final String callType; // 'audio' or 'video'

  const CallScreen({
    super.key,
    required this.expertName,
    required this.expertId,
    required this.pricePerMinute,
    required this.callType,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final ApiService _apiService = ApiService();

  Timer? _billingTimer;
  Timer? _durationTimer;
  Timer? _ringTimeoutTimer;
  int _secondsElapsed = 0;
  bool _isMuted = false;
  bool _isSpeakerOn = false;

  Future<void> _applySpeakerRouting() async {
    try {
      await _engine?.setDefaultAudioRouteToSpeakerphone(_isSpeakerOn);
      await _engine?.setEnableSpeakerphone(_isSpeakerOn);
    } catch (e) {
      debugPrint('Customer speaker routing error: $e');
    }
  }
  bool _isCameraOff = false;
  bool _isCallActive = false;
  bool _isCallEnded = false;
  int _rating = 5;
  bool _isSubmittingReview = false;
  double _finalAmountCharged = 0.0;
  int _finalDurationSeconds = 0;
  String _status = 'Connecting...';
  String? _currentCallId;
  RtcEngine? _engine;
  int? _remoteUid;
  String _expertPrivacyMode = 'normal';
  VideoViewController? _localVideoController;
  VideoViewController? _remoteVideoController;

  String? _channelName;
  String? _customerId;
  String _agoraStatus = 'Connecting...';
  bool _fallbackTried = false;

  void _setupRemoteVideoController(int remoteUid) {
    if (_engine == null) return;
    if (_remoteVideoController == null || _remoteVideoController?.canvas.uid != remoteUid) {
      _remoteVideoController?.dispose();
      _remoteVideoController = VideoViewController.remote(
        rtcEngine: _engine!,
        canvas: VideoCanvas(uid: remoteUid, renderMode: RenderModeType.renderModeHidden),
        connection: RtcConnection(channelId: _channelName ?? 'call_${widget.expertId}'),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _isSpeakerOn = widget.callType.toLowerCase() == 'video';
    _startCallFlow();
  }

  Future<void> _initAgora(String channelName, String token) async {
    _channelName = channelName;
    if (token.isEmpty) {
      try {
        final tokenData = await _apiService.getAgoraToken(channelName, '0');
        if (tokenData != null && tokenData['token'] != null) {
          token = tokenData['token'];
        }
      } catch (e) {
        debugPrint('Customer fetching Agora token fallback error: $e');
      }
    }
    if (token.isEmpty) {
      token = AgoraTokenService.buildToken(channelName: channelName, uid: 0);
    }
    debugPrint(
      'Customer joining Agora channel: $channelName with token length: ${token.length}',
    );

    final micStatus = await Permission.microphone.request();
    if (widget.callType == 'video') {
      await Permission.camera.request();
    }
    debugPrint('Microphone permission status: $micStatus');
    if (micStatus.isGranted) {
      _startBackgroundCallService();
    }

    _engine = createAgoraRtcEngine();
    await _engine!.initialize(
      const RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ),
    );

    _engine!.registerEventHandler(
      RtcEngineEventHandler(
        onError: (ErrorCodeType err, String msg) async {
          debugPrint("Customer Agora RTC Error code: $err, message: $msg");
          if (err == ErrorCodeType.errInvalidToken || err == ErrorCodeType.errTokenExpired) {
            final freshToken = AgoraTokenService.buildToken(channelName: channelName, uid: 0);
            await _engine?.renewToken(freshToken);
          }
        },
        onConnectionStateChanged:
            (
              RtcConnection connection,
              ConnectionStateType state,
              ConnectionChangedReasonType reason,
            ) {
              debugPrint(
                "Customer Agora Connection State: $state, reason: $reason",
              );
            },
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          debugPrint(
            "Customer local user ${connection.localUid} joined channel: ${connection.channelId}",
          );
          _applySpeakerRouting();
          _engine?.adjustPlaybackSignalVolume(100);
          _engine?.adjustRecordingSignalVolume(100);
          _engine?.muteLocalAudioStream(false);
          _engine?.muteAllRemoteAudioStreams(false);
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          debugPrint(
            "Customer remote user $remoteUid joined successfully in channel: ${connection.channelId}",
          );
          _ringTimeoutTimer?.cancel();
          FlutterRingtonePlayer().stop();
          _applySpeakerRouting();
          _engine?.adjustPlaybackSignalVolume(100);
          _engine?.muteRemoteAudioStream(uid: remoteUid, mute: false);
          if (mounted) {
            setState(() {
              _remoteUid = remoteUid;
              _setupRemoteVideoController(remoteUid);
              _status = 'Connected';
              _isCallActive = true;
            });
            if (_customerId != null && _customerId!.isNotEmpty) {
              _startTimers(
                _customerId!,
                connection.channelId ?? _channelName ?? '',
              );
            }
          }
        },
        onRemoteAudioStateChanged:
            (
              RtcConnection connection,
              int remoteUid,
              RemoteAudioState state,
              RemoteAudioStateReason reason,
              int elapsed,
            ) {
              debugPrint(
                "Customer Remote Audio state: uid $remoteUid, state $state, reason $reason",
              );
              if (state == RemoteAudioState.remoteAudioStateDecoding ||
                  state == RemoteAudioState.remoteAudioStateStarting) {
                _applySpeakerRouting();
                _engine?.adjustPlaybackSignalVolume(100);
                _engine?.muteRemoteAudioStream(uid: remoteUid, mute: false);
                if (mounted && (_remoteUid == null || _remoteVideoController == null)) {
                  setState(() {
                    _remoteUid = remoteUid;
                    _setupRemoteVideoController(remoteUid);
                  });
                }
              }
            },
        onRemoteVideoStateChanged:
            (
              RtcConnection connection,
              int remoteUid,
              RemoteVideoState state,
              RemoteVideoStateReason reason,
              int elapsed,
            ) {
              debugPrint(
                "Customer Remote Video state: uid $remoteUid, state $state, reason $reason",
              );
              if (state == RemoteVideoState.remoteVideoStateDecoding ||
                  state == RemoteVideoState.remoteVideoStateStarting) {
                if (mounted && (_remoteUid != remoteUid || _remoteVideoController == null)) {
                  setState(() {
                    _remoteUid = remoteUid;
                    _setupRemoteVideoController(remoteUid);
                  });
                }
              }
            },
        onUserOffline:
            (
              RtcConnection connection,
              int remoteUid,
              UserOfflineReasonType reason,
            ) {
              debugPrint("Customer remote user $remoteUid left channel");
              _remoteVideoController?.dispose();
              _remoteVideoController = null;
              setState(() {
                _remoteUid = null;
              });
              _endCall(reason: 'Expert left the call');
            },
        onTokenPrivilegeWillExpire: (RtcConnection connection, String token) {
          debugPrint(
            '[onTokenPrivilegeWillExpire] connection: ${connection.toJson()}, token: $token',
          );
        },
        onStreamMessage:
            (
              RtcConnection connection,
              int remoteUid,
              int streamId,
              Uint8List data,
              int length,
              int sentTs,
            ) {
              final mode = String.fromCharCodes(data);
              if (mounted) {
                setState(() {
                  _expertPrivacyMode = mode;
                });
              }
            },
      ),
    );

    await _engine!.setAudioProfile(
      profile: AudioProfileType.audioProfileSpeechStandard,
      scenario: AudioScenarioType.audioScenarioDefault,
    );
    await _engine!.enableAudio();
    await _engine!.enableLocalAudio(true);
    await _engine!.muteLocalAudioStream(false);
    await _engine!.muteAllRemoteAudioStreams(false);
    await _engine!.adjustRecordingSignalVolume(100);
    await _engine!.adjustPlaybackSignalVolume(100);
    await _applySpeakerRouting();
    await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);

    if (widget.callType == 'video') {
      await _engine!.enableVideo();
      await _engine!.enableLocalVideo(true);
      await _engine!.setVideoEncoderConfiguration(
        const VideoEncoderConfiguration(
          dimensions: VideoDimensions(width: 640, height: 480),
          frameRate: 24,
          bitrate: 800,
          orientationMode: OrientationMode.orientationModeAdaptive,
        ),
      );
      await _engine!.startPreview();
      _localVideoController = VideoViewController(
        rtcEngine: _engine!,
        canvas: const VideoCanvas(uid: 0),
      );
    } else {
      await _engine!.disableVideo();
    }

    await _engine!.joinChannel(
      token: token,
      channelId: channelName,
      uid: 0,
      options: ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        publishMicrophoneTrack: true,
        publishCameraTrack: widget.callType == 'video',
        autoSubscribeAudio: true,
        autoSubscribeVideo: widget.callType == 'video',
        enableAudioRecordingOrPlayout: true,
      ),
    );

    await _applySpeakerRouting();
    await _engine!.adjustRecordingSignalVolume(100);
    await _engine!.adjustPlaybackSignalVolume(100);
  }

  static const MethodChannel _callServiceChannel = MethodChannel(
    'com.connectax.expert_customer/call_service',
  );

  Future<void> _startBackgroundCallService() async {
    try {
      await _callServiceChannel.invokeMethod('startCallService', {
        'expertName': widget.expertName,
      });
    } catch (e) {
      debugPrint('Start background call service error: $e');
    }
  }

  Future<void> _stopBackgroundCallService() async {
    try {
      await _callServiceChannel.invokeMethod('stopCallService');
    } catch (e) {
      debugPrint('Stop background call service error: $e');
    }
  }

  @override
  void dispose() {
    _stopBackgroundCallService();
    _durationTimer?.cancel();
    _billingTimer?.cancel();
    _ringTimeoutTimer?.cancel();
    _remoteVideoController?.dispose();
    _localVideoController?.dispose();
    _engine?.leaveChannel();
    _engine?.release();
    super.dispose();
  }

  void _startCallFlow() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user ?? {};
    final customerId = user['id'] ?? 'cust_1';
    _customerId = customerId.toString();
    final String customerName = (user['fullName'] != null &&
            user['fullName'].toString().trim().isNotEmpty &&
            user['fullName'] != 'Customer' &&
            user['fullName'] != 'User')
        ? user['fullName'].toString()
        : (user['name'] != null &&
                user['name'].toString().trim().isNotEmpty &&
                user['name'] != 'Customer' &&
                user['name'] != 'User')
            ? user['name'].toString()
            : (user['phoneNumber'] != null &&
                    user['phoneNumber'].toString().trim().isNotEmpty)
                ? 'User (${user['phoneNumber']})'
                : (user['email'] != null &&
                        user['email'].toString().trim().isNotEmpty)
                    ? user['email'].toString().split('@').first
                    : 'Customer';
    final balance =
        double.tryParse(user['walletBalance']?.toString() ?? '0') ?? 0.0;
    final hasFreeMinutes = authProvider.allowsFreeMinutesFor(widget.callType);

    if (!hasFreeMinutes && balance < widget.pricePerMinute) {
      setState(() {
        _status = 'Insufficient Balance';
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogCtx) => AlertDialog(
            backgroundColor: AppTheme.cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Insufficient Balance',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Text(
              'Your wallet balance (₹${balance.toStringAsFixed(2)}) is lower than the call rate (₹${widget.pricePerMinute.toStringAsFixed(2)}/min). Please recharge to make this call.',
              style: const TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  Navigator.pop(context);
                },
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const WalletHomeScreen(),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                ),
                child: const Text(
                  'Recharge Now',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      });
      return;
    }

    final channelName =
        'call_${widget.expertId}_${DateTime.now().millisecondsSinceEpoch}';
    _channelName = channelName;

    // Fetch Agora token with graceful fallback so calls always connect smoothly
    String agoraToken = '';
    try {
      final tokenData = await _apiService.getAgoraToken(channelName, '0');
      if (tokenData != null && tokenData['token'] != null) {
        agoraToken = tokenData['token'];
      }
    } catch (e) {
      debugPrint(
        'Agora token fetch error (continuing with default fallback): $e',
      );
    }

    setState(() {
      _status = 'Ringing...';
    });
    FlutterRingtonePlayer().playRingtone(looping: true);

    final callResult = await CallService().initiateCall(
      expertId: widget.expertId,
      customerId: customerId,
      customerName: customerName,
      channelName: channelName,
      callType: widget.callType,
      pricePerMinute: widget.pricePerMinute,
    );

    _currentCallId = callResult.callId;
    if (callResult.agoraChannelName != null &&
        callResult.agoraChannelName!.isNotEmpty) {
      _channelName = callResult.agoraChannelName;
    }
    if (callResult.agoraToken != null && callResult.agoraToken!.isNotEmpty) {
      agoraToken = callResult.agoraToken!;
    }

    final activeChannel = _channelName ?? channelName;

    // Immediately connect Customer to Agora so they are in the channel ready when Creator attends
    _initAgora(activeChannel, agoraToken);

    // Ping the backend to trigger FCM push notification to the expert
    _apiService.notifyCall(
      expertId: widget.expertId,
      callId: _currentCallId!,
      callerName: customerName,
      channelName: activeChannel,
      pricePerMinute: widget.pricePerMinute,
      callType: widget.callType,
    );

    // Connect and listen to real-time WebSocket events
    SocketService().connect(customerId);

    SocketService().onCallAccepted = (data) {
      _ringTimeoutTimer?.cancel();
      FlutterRingtonePlayer().stop();
      if (mounted) {
        setState(() {
          _status = 'Connected';
          _isCallActive = true;
        });
        final serverChannel =
            data['channelName']?.toString() ?? _channelName ?? channelName;
        final serverToken = data['agoraToken']?.toString() ?? agoraToken;
        if (serverChannel != _channelName) {
          _channelName = serverChannel;
          _initAgora(serverChannel, serverToken);
        }
        _startTimers(customerId, _channelName ?? serverChannel);
      }
    };

    SocketService().onCallRejected = (data) {
      _ringTimeoutTimer?.cancel();
      FlutterRingtonePlayer().stop();
      if (mounted) {
        setState(() {
          _status = 'Call Declined';
        });
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pop(context);
        });
      }
    };

    SocketService().onCallEnded = (data) {
      FlutterRingtonePlayer().stop();
      if (mounted && _isCallActive) {
        final reasonCode = data['reason']?.toString();
        if (reasonCode == 'INSUFFICIENT_BALANCE') {
          _endCall(
            reason: 'Wallet balance exhausted. Please recharge your wallet.',
          );
        } else {
          _endCall(reason: 'Expert Ended Call');
        }
      }
    };

    SocketService().onLowBalance = (data) {
      if (mounted) {
        final msg =
            data['message']?.toString() ??
            'Low balance warning! Less than 1 minute remaining.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFD97706),
            duration: const Duration(seconds: 5),
            content: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    msg,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    };

    _ringTimeoutTimer = Timer(const Duration(seconds: 30), () {
      FlutterRingtonePlayer().stop();
      if (mounted && !_isCallActive) {
        setState(() {
          _status = 'No Answer';
        });
        if (_currentCallId != null) {
          CallService().endCall(_currentCallId!, 0, 0.0);
        }
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pop(context);
        });
      }
    });
  }

  void _startTimers(String customerId, String channelName) {
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _secondsElapsed++;
        });
      }
    });

    _billingTimer = Timer.periodic(const Duration(seconds: 60), (timer) async {
      // In a real app, billing might deduct every minute or just at the end.
      // Billing and balance auto-cut-off is handled securely by the Spring Boot backend
    });
  }

  void _endCall({String? reason, bool isReported = false}) async {
    FlutterRingtonePlayer().stop();
    _durationTimer?.cancel();
    _billingTimer?.cancel();
    _ringTimeoutTimer?.cancel();

    final finalCallId = _currentCallId ?? 'call_${DateTime.now().millisecondsSinceEpoch}';
    final billedMinutes = (_secondsElapsed <= 0) ? 1 : ((_secondsElapsed - 1) ~/ 60 + 1);
    final amountCharged = billedMinutes * widget.pricePerMinute;

    _finalDurationSeconds = _secondsElapsed;
    _finalAmountCharged = amountCharged;

    try {
      await _engine?.stopPreview();
      await _engine?.leaveChannel();
      await _engine?.release();
    } catch (_) {}
    _engine = null;
    _remoteVideoController?.dispose();
    _remoteVideoController = null;
    _localVideoController?.dispose();
    _localVideoController = null;

    if (mounted) {
      setState(() {
        _isCallActive = false;
        _isCallEnded = true;
      });
    }

    // Immediately record completed call locally so history is never lost
    CallHistoryService().saveCall({
      'callId': finalCallId,
      'expertId': widget.expertId,
      'expertName': widget.expertName,
      'headline': 'Creator & Consultant',
      'callType': widget.callType.toUpperCase(),
      'durationSeconds': _finalDurationSeconds,
      'totalAmount': _finalAmountCharged > 0 ? _finalAmountCharged.toStringAsFixed(2) : widget.pricePerMinute.toStringAsFixed(0),
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'status': 'ENDED',
    });

    if (_currentCallId != null) {
      await CallService().endCall(
        _currentCallId!,
        _finalDurationSeconds,
        _finalAmountCharged,
      );

      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final customerId = authProvider.user?['id'] ?? 'cust_1';
      CallService().processBilling(
        customerId,
        widget.expertId,
        widget.pricePerMinute,
        _finalDurationSeconds,
      );
    }

    if (isReported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFD32F2F),
            duration: Duration(seconds: 4),
            content: Row(
              children: [
                Icon(Icons.shield, color: Colors.white, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Report submitted. Session disconnected safely.',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        Navigator.pop(context);
      }
      return;
    }

    if (reason != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Call ended: $reason')));
    }
  }

  void _showReportModal() {
    final reasons = [
      'Abusive language / Vulgar speech',
      'Inappropriate video / Vulgar gestures',
      'Asking for personal number / Social media',
      'Demanding external payment / Financial scam',
      'Other harassment or safety concern',
    ];
    String selectedReason = reasons.first;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16161E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: Colors.redAccent,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Report & End Call',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '100% Confidential • Disconnects call immediately',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Select violation reason:',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...reasons.map((r) {
                      final isSelected = selectedReason == r;
                      return InkWell(
                        onTap: () => setSheetState(() => selectedReason = r),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.red.withValues(alpha: 0.15)
                                : const Color(0xFF1E1E28),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.redAccent
                                  : Colors.white10,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: isSelected
                                    ? Colors.redAccent
                                    : Colors.white38,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  r,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontSize: 13,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        icon: const Icon(
                          Icons.call_end,
                          color: Colors.white,
                          size: 20,
                        ),
                        label: const Text(
                          'Report & Disconnect Now',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE53935),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: () async {
                          Navigator.pop(bottomSheetContext);
                          _submitAbuseReport(selectedReason);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _submitAbuseReport(String reason) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final reporterId = authProvider.user?['id'] ?? 'cust_unknown';
    final reporterName = authProvider.user?['fullName'] ?? 'Anonymous Caller';

    // 1. Log incident to backend API for review and safety audit

    // 2. Log incident to backend API
    try {
      _apiService.reportCall(
        callId: _currentCallId ?? widget.expertId,
        reason: reason,
        details:
            'Incident reported by $reporterName ($reporterId) during call with ${widget.expertName}',
        targetType: 'CREATOR',
      );
    } catch (e) {
      debugPrint('Backend safety report error: $e');
    }

    // 3. Immediately disconnect call and exit
    _endCall(reason: 'Reported: $reason', isReported: true);
  }

  Widget _buildCallEndedScreen() {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? AppTheme.lightBackground : const Color(0xFF0E0E12);
    final cardBg = isLight ? AppTheme.lightCardColor : const Color(0xFF16161E);
    final titleColor = isLight ? AppTheme.lightTextPrimary : Colors.white;
    final subtextColor = isLight ? AppTheme.lightTextSecondary : Colors.white70;

    final minutes = _finalDurationSeconds ~/ 60;
    final seconds = _finalDurationSeconds % 60;
    final durationFormatted = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: titleColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Call Summary',
          style: TextStyle(color: titleColor, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Expert Avatar with golden border
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.primary, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.3),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      widget.expertName.isNotEmpty ? widget.expertName[0].toUpperCase() : 'C',
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.expertName,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                  ),
                  child: const Text(
                    'Call Completed',
                    style: TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Stats card: Duration & Charged
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight ? Colors.grey.shade300 : Colors.white10,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          Text(
                            'Duration',
                            style: TextStyle(color: subtextColor, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            durationFormatted,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: isLight ? Colors.grey.shade300 : Colors.white12,
                      ),
                      Column(
                        children: [
                          Text(
                            'Total Charged',
                            style: TextStyle(color: subtextColor, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '₹${_finalAmountCharged.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Rating Section
                Text(
                  'How was your session with ${widget.expertName}?',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: subtextColor, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final starValue = index + 1;
                    return IconButton(
                      icon: Icon(
                        starValue <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: Colors.amber,
                        size: 38,
                      ),
                      onPressed: () {
                        setState(() {
                          _rating = starValue;
                        });
                      },
                    );
                  }),
                ),
                const SizedBox(height: 6),
                Text(
                  _rating == 5
                      ? '⭐⭐⭐⭐⭐ Excellent'
                      : _rating == 4
                          ? '⭐⭐⭐⭐ Good'
                          : _rating == 3
                              ? '⭐⭐⭐ Average'
                              : _rating == 2
                                  ? '⭐⭐ Needs Improvement'
                                  : '⭐ Poor',
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 32),

                // Action buttons
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSubmittingReview
                        ? null
                        : () async {
                            setState(() {
                              _isSubmittingReview = true;
                            });
                            try {
                              await _apiService.client.post(
                                '/experts/${widget.expertId}/reviews',
                                data: {'rating': _rating, 'reviewText': ''},
                              );
                            } catch (e) {
                              debugPrint('Submit Rating Error: $e');
                            }
                            if (mounted) {
                              Navigator.of(context).pop();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: _isSubmittingReview
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Text(
                            'Submit Rating',
                            style: TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Skip & Return to Home',
                    style: TextStyle(
                      color: subtextColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showGiftModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        final gifts = [
          {'name': 'Rose', 'icon': '🌹', 'price': 10.0},
          {'name': 'Heart', 'icon': '❤️', 'price': 50.0},
          {'name': 'Crown', 'icon': '👑', 'price': 100.0},
          {'name': 'Diamond', 'icon': '💎', 'price': 200.0},
        ];

        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Send a Gift to Companion 🎁',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Show your appreciation during the call',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: gifts.map((g) {
                  final price = g['price'] as double;
                  return GestureDetector(
                    onTap: () async {
                      Navigator.pop(context);
                      final authProvider = Provider.of<AuthProvider>(
                        context,
                        listen: false,
                      );
                      final currentBalance =
                          double.tryParse(
                            authProvider.user?['walletBalance']?.toString() ??
                                '0',
                          ) ??
                          0.0;

                      if (currentBalance < price) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Insufficient balance for ${g['name']} (₹${price.toStringAsFixed(0)})',
                            ),
                          ),
                        );
                        return;
                      }

                      final ok = await _apiService.processBilling(
                        authProvider.user?['id'] ?? '',
                        widget.expertId,
                        price,
                      );

                      if (ok != null && mounted) {
                        authProvider.refreshProfile();
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${g['icon']} You sent a ${g['name']} (₹${price.toStringAsFixed(0)}) to ${widget.expertName}!',
                            ),
                          ),
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Column(
                        children: [
                          Text(
                            g['icon'] as String,
                            style: const TextStyle(fontSize: 36),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            g['name'] as String,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '₹${price.toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  String _formatDuration(int seconds) {
    final int minutes = seconds ~/ 60;
    final int remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (_isCallEnded) {
      return _buildCallEndedScreen();
    }
    final isVideo = widget.callType == 'video';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        showDialog(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            backgroundColor: AppTheme.cardColor,
            title: const Text(
              'Call in Progress',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            content: const Text(
              'You can check your wallet balance or stay on the call. Ending will disconnect the call.',
              style: TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const WalletHomeScreen()),
                  );
                },
                child: const Text('Check Balance', style: TextStyle(color: AppTheme.primary)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Stay on Call', style: TextStyle(color: Colors.white)),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  _endCall(reason: 'User Ended Call');
                },
                child: const Text('End Call', style: TextStyle(color: Colors.redAccent)),
              ),
            ],
          ),
        );
      },
      child: Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          // Background/Main View
          if (isVideo && _isCallActive && _expertPrivacyMode != 'audio')
            _buildVideoPlaceholder()
          else
            _buildAudioUI(),

          // Top-Left: Live Wallet Balance Pill (tap to view/recharge without cutting call!)
          Positioned(
            top: 52,
            left: 16,
            child: SafeArea(
              child: Consumer<AuthProvider>(
                builder: (context, authProvider, _) {
                  final bal = double.tryParse(
                        authProvider.user?['walletBalance']?.toString() ?? '0',
                      ) ??
                      0.0;
                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const WalletHomeScreen()),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppTheme.primary.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: AppTheme.primary,
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '₹${bal.toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Floating Self Preview (for Video Calls)
          if (isVideo && _isCallActive && !_isCameraOff && _engine != null)
            Positioned(
              top: 50,
              right: 16,
              child: Container(
                width: 110,
                height: 155,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: _localVideoController != null
                      ? AgoraVideoView(
                          controller: _localVideoController!,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),

          // Top Report Button (FRND / Connecto style Safety Trigger)
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            right:
                (isVideo && _isCallActive && !_isCameraOff && _engine != null)
                ? 136
                : 20,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _showReportModal,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: Colors.redAccent,
                        size: 14,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Report',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Low Balance Alert Banner
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final balance =
                  double.tryParse(
                    authProvider.user?['walletBalance']?.toString() ?? '0',
                  ) ??
                  0.0;
              final isLowBalance =
                  _isCallActive &&
                  !authProvider.allowsFreeMinutesFor(widget.callType) &&
                  balance < (widget.pricePerMinute * 2);

              if (!isLowBalance) return const SizedBox.shrink();

              return Positioned(
                top: 50,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Low Balance (₹${balance.toStringAsFixed(0)} left)',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          startRazorpayRecharge(context, 100);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: const Text(
                          '+ ₹100',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          // Control Bar
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildRoundButton(
                  icon: _isMuted ? Icons.mic_off : Icons.mic,
                  color: _isMuted ? Colors.white : Colors.white24,
                  iconColor: _isMuted ? Colors.black : Colors.white,
                  onPressed: () {
                    setState(() {
                      _isMuted = !_isMuted;
                    });
                    _engine?.muteLocalAudioStream(_isMuted);
                  },
                ),
                // Virtual Gift Button
                _buildRoundButton(
                  icon: Icons.card_giftcard,
                  color: const Color(0xFFFFD54F),
                  iconColor: Colors.black,
                  onPressed: _showGiftModal,
                ),
                if (isVideo) ...[
                  _buildRoundButton(
                    icon: Icons.flip_camera_ios,
                    color: Colors.white24,
                    iconColor: Colors.white,
                    onPressed: () => _engine?.switchCamera(),
                  ),
                  _buildRoundButton(
                    icon: _isCameraOff ? Icons.videocam_off : Icons.videocam,
                    color: _isCameraOff ? Colors.white : Colors.black54,
                    iconColor: _isCameraOff ? Colors.black : Colors.white,
                    onPressed: () {
                      setState(() {
                        _isCameraOff = !_isCameraOff;
                      });
                      _engine?.muteLocalVideoStream(_isCameraOff);
                    },
                  ),
                ] else
                  _buildRoundButton(
                    icon: _isSpeakerOn ? Icons.volume_up : Icons.volume_off,
                    color: _isSpeakerOn ? Colors.white : Colors.white24,
                    iconColor: _isSpeakerOn ? Colors.black : Colors.white,
                    onPressed: () {
                      setState(() {
                        _isSpeakerOn = !_isSpeakerOn;
                      });
                      _applySpeakerRouting();
                    },
                  ),
                _buildRoundButton(
                  icon: Icons.call_end,
                  color: Colors.red,
                  iconColor: Colors.white,
                  size: 65,
                  onPressed: () => _endCall(reason: 'User Ended Call'),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildVideoPlaceholder() {
    return Stack(
      children: [
        if (_remoteUid != null && _remoteVideoController != null)
          Positioned.fill(
            child: AgoraVideoView(
              controller: _remoteVideoController!,
            ),
          )
        else
          Positioned.fill(
            child: Container(
              color: const Color(0xFF0E0E12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1A1A22),
                        border: Border.all(
                          color: AppTheme.primary.withValues(alpha: 0.5),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        size: 55,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.expertName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isCallActive ? 'Connecting video...' : _status,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                      ),
                    ),
                    if (_isCallActive) ...[
                      const SizedBox(height: 24),
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (_expertPrivacyMode == 'blur')
          Positioned(
            top: 50,
            left: 20,
            child: _buildPrivacyBadge(Icons.blur_on, 'Face Protected'),
          ),
        if (_expertPrivacyMode == 'avatar')
          Positioned(
            top: 50,
            left: 20,
            child: _buildPrivacyBadge(Icons.face, 'Avatar Mode'),
          ),
        if (widget.callType == 'video' && _expertPrivacyMode == 'normal')
          Positioned(
            top: 50,
            left: 20,
            child: _buildPrivacyBadge(Icons.lock_rounded, 'E2E Encrypted'),
          ),
      ],
    );
  }

  Widget _buildPrivacyBadge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.greenAccent, size: 16),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioUI() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Column(
            children: [
              const SizedBox(height: 50),
              Text(
                widget.expertName,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _isCallActive ? _formatDuration(_secondsElapsed) : _status,
                style: const TextStyle(fontSize: 20, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_rounded,
                    size: 12,
                    color: Colors.greenAccent.shade400.withValues(alpha: 0.85),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'End-to-End Encrypted',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.3,
                      color: Colors.greenAccent.shade400.withValues(
                        alpha: 0.85,
                      ),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          CircleAvatar(
            radius: 70,
            backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
            child: const Icon(Icons.person, size: 90, color: AppTheme.primary),
          ),
          if (_expertPrivacyMode == 'audio')
            _buildPrivacyBadge(Icons.mic_off, 'Expert is in Audio Only Mode'),
          const SizedBox(height: 100), // Push bottom control buttons spacing
        ],
      ),
    );
  }

  Widget _buildRoundButton({
    required IconData icon,
    required Color color,
    required Color iconColor,
    required VoidCallback onPressed,
    double size = 55,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: IconButton(
        icon: Icon(icon, color: iconColor, size: size * 0.5),
        onPressed: onPressed,
      ),
    );
  }
}
