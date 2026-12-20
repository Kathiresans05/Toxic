import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expert_professional/constants.dart';

class ApiService {
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AppConstants.baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      contentType: Headers.jsonContentType,
    ),
  );

  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  Dio get client => _dio;

  Future<Map<String, dynamic>?> loginWithEmail(
    String email,
    String password,
  ) async {
    try {
      final response = await _dio.post(
        '/auth/login-email',
        data: {'email': email, 'password': password},
      );
      return response.data;
    } catch (e) {
      print('Login Email Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getExpertProfile() async {
    try {
      final response = await _dio.get('/experts/profile');
      return response.data;
    } catch (e) {
      print('Get Expert Profile Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getExpertStats() async {
    try {
      final response = await _dio.get('/experts/stats');
      return response.data;
    } catch (e) {
      print('Get Expert Stats Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> uploadAvatar(
    List<int> bytes, {
    String filename = 'avatar.jpg',
  }) async {
    try {
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          bytes,
          filename: filename,
        ),
      });
      final response = await _dio.post(
        '/experts/avatar',
        data: formData,
        options: Options(contentType: Headers.multipartFormDataContentType),
      );
      if (response.data is Map) {
        return {
          'avatarUrl': response.data['avatarUrl']?.toString(),
          'error': response.data['error']?.toString(),
        };
      }
      return {'error': 'Unexpected server response'};
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data['error'] ?? e.response?.data['message'] ?? e.message)
          : (e.response?.statusCode != null ? 'HTTP ${e.response?.statusCode}' : e.message);
      print('Upload Avatar DioError: $msg');
      return {'error': msg?.toString() ?? 'Network error'};
    } catch (e) {
      print('Upload Avatar Error: $e');
      return {'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>?> recordCompletedCall({
    int durationSeconds = 225,
    double amountCharged = 25.0,
  }) async {
    try {
      final response = await _dio.post(
        '/calls/record',
        data: {
          'durationSeconds': durationSeconds,
          'amountCharged': amountCharged,
        },
      );
      return response.data;
    } catch (e) {
      print('Record Call Error: $e');
      return null;
    }
  }

  Future<List<dynamic>?> getCallHistory() async {
    try {
      final response = await _dio.get('/calls/history');
      return response.data;
    } catch (e) {
      print('Get Call History Error: $e');
      return [];
    }
  }

  Future<bool> deleteCallHistoryItem(String callId) async {
    try {
      if (callId.isEmpty) return false;
      final response = await _dio.delete('/calls/history/$callId');
      return response.statusCode == 200;
    } catch (e) {
      print('Delete Call History Error: $e');
      return false;
    }
  }

  Future<bool> clearCallHistory() async {
    try {
      final response = await _dio.delete('/calls/history');
      return response.statusCode == 200;
    } catch (e) {
      print('Clear Call History Error: $e');
      return false;
    }
  }

  Future<List<dynamic>?> getExpertReviews() async {
    try {
      final response = await _dio.get('/experts/reviews');
      return response.data;
    } catch (e) {
      print('Get Expert Reviews Error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> getExpertEarnings(String filter) async {
    try {
      final response = await _dio.get(
        '/experts/earnings',
        queryParameters: {
          'filter': filter.toLowerCase().contains('week')
              ? 'week'
              : filter.toLowerCase().contains('month')
              ? 'month'
              : 'today',
        },
      );
      return response.data;
    } catch (e) {
      print('Get Expert Earnings Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> toggleExpertStatus(
    bool isOnline, {
    String? expertId,
    String? userId,
    String? phoneNumber,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      final options = (token != null && token.isNotEmpty)
          ? Options(headers: {'Authorization': 'Bearer $token'})
          : null;

      final response = await _dio.put(
        '/experts/status',
        data: {
          'isOnline': isOnline,
          'available': isOnline,
          if (expertId != null && expertId.isNotEmpty) 'expertId': expertId,
          if (userId != null && userId.isNotEmpty) 'userId': userId,
          if (phoneNumber != null && phoneNumber.isNotEmpty) 'phoneNumber': phoneNumber,
        },
        options: options,
      );
      return response.data;
    } catch (e) {
      print('Toggle Expert Status Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> updateExpertProfile({
    String? headline,
    String? bio,
    int? experienceYears,
    List<String>? languages,
    double? audioRate,
    double? videoRate,
    String? aadhaarNumber,
    String? panNumber,
    String? voiceSampleUrl,
  }) async {
    try {
      final response = await _dio.put(
        '/experts/profile',
        data: {
          'headline': ?headline,
          'bio': ?bio,
          'experienceYears': ?experienceYears,
          'languages': ?languages,
          'audioRate': ?audioRate,
          'videoRate': ?videoRate,
          'aadhaarNumber': ?aadhaarNumber,
          'panNumber': ?panNumber,
          'voiceSampleUrl': ?voiceSampleUrl,
        },
      );
      return response.data;
    } catch (e) {
      print('Update Expert Profile Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> requestPayoutWithdrawal(
    double amount,
    Map<String, dynamic> methodDetails,
  ) async {
    try {
      final String method = methodDetails['method'] ?? 'UPI';
      final String upiId = (methodDetails['upiId'] ?? '').toString().trim();
      final String accNum = (methodDetails['accountNumber'] ?? '').toString().trim();
      final String ifsc = (methodDetails['ifsc'] ?? '').toString().trim();
      final String bankName = (methodDetails['bankName'] ?? '').toString().trim();
      final String holder = (methodDetails['accountHolder'] ?? '').toString().trim();
      final String accountDetails = method == 'UPI'
          ? upiId
          : 'A/C: $accNum, IFSC: $ifsc, Bank: $bankName ($holder)';

      final response = await _dio.post(
        '/users/payout-request',
        data: {
          'amount': amount,
          'payoutMethod': method,
          'upiId': method == 'UPI' ? upiId : null,
          'accountNumber': method == 'Bank' ? accNum : null,
          'ifsc': method == 'Bank' ? ifsc : null,
          'accountDetails': accountDetails,
        },
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data);
      }
      return {'success': true};
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data['error'] ?? e.response?.data['message'] ?? e.message)
          : (e.message ?? 'Network error');
      print('Request Payout DioError: $msg');
      return {'success': false, 'error': msg.toString()};
    } catch (e) {
      print('Request Payout Error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<List<dynamic>> getMyPayoutHistory() async {
    try {
      final response = await _dio.get('/users/payouts');
      if (response.data is List) {
        return response.data as List<dynamic>;
      }
      return [];
    } catch (e) {
      print('Get Payout History Error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> getSettings() async {
    try {
      final response = await _dio.get('/users/settings');
      if (response.statusCode == 200 && response.data != null) {
        return Map<String, dynamic>.from(response.data);
      }
      return null;
    } catch (e) {
      print('Get Settings Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getAgoraToken(
    String channelName,
    String uid,
  ) async {
    try {
      final response = await _dio.get(
        '/calls/token',
        queryParameters: {'channelName': channelName, 'uid': uid},
      );
      return response.data;
    } catch (e) {
      print('Get Agora Token Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> acceptCall(String callId) async {
    try {
      final response = await _dio.post('/calls/$callId/accept');
      return response.data != null ? Map<String, dynamic>.from(response.data) : null;
    } catch (e) {
      print('Accept Call Error: $e');
      return null;
    }
  }

  Future<bool> rejectCall(String callId) async {
    try {
      final response = await _dio.post('/calls/$callId/reject');
      return response.statusCode == 200;
    } catch (e) {
      print('Reject Call Error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> endCall(String callId) async {
    try {
      final response = await _dio.post('/calls/$callId/end');
      return response.data != null ? Map<String, dynamic>.from(response.data) : null;
    } catch (e) {
      print('End Call Error: $e');
      return null;
    }
  }

  Future<bool> reportCall({
    required String callId,
    required String reason,
    String details = '',
    String targetType = 'CUSTOMER',
  }) async {
    try {
      final response = await _dio.post('/calls/$callId/report', data: {
        'reason': reason,
        'details': details,
        'targetType': targetType,
      });
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      print('Report Call Error: $e');
      return false;
    }
  }
}

