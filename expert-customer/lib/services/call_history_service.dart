import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CallHistoryService {
  static final CallHistoryService _instance = CallHistoryService._internal();
  factory CallHistoryService() => _instance;
  CallHistoryService._internal();

  static const String _kLegacyGlobalKey = 'local_call_history';

  Future<String?> _getUserScopedKey() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('user_id')?.trim();
    if (userId == null || userId.isEmpty) {
      return null;
    }
    return 'local_call_history_$userId';
  }

  /// Remove the old shared global cache key so accounts never leak call history
  Future<void> clearLegacyCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLegacyGlobalKey);
    } catch (e) {
      debugPrint('Error clearing legacy call history: $e');
    }
  }

  /// Save or update a call record in per-user local storage
  Future<void> saveCall(Map<String, dynamic> callRecord) async {
    try {
      final key = await _getUserScopedKey();
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(key) ?? [];
      final List<Map<String, dynamic>> records = [];

      for (final raw in rawList) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            records.add(decoded);
          }
        } catch (_) {}
      }

      final callId = callRecord['callId']?.toString() ?? '';
      
      // Update existing if exists, else insert at top
      final existingIndex = records.indexWhere((r) =>
          (r['callId'] != null && r['callId'].toString() == callId && callId.isNotEmpty));

      if (existingIndex >= 0) {
        records[existingIndex] = {
          ...records[existingIndex],
          ...callRecord,
        };
      } else {
        records.insert(0, callRecord);
      }

      // Cap to 50 records
      final capped = records.take(50).toList();
      final encoded = capped.map((r) => jsonEncode(r)).toList();
      await prefs.setStringList(key, encoded);
    } catch (e) {
      debugPrint('Error saving local call history: $e');
    }
  }

  /// Get locally cached calls for the currently logged-in user only
  Future<List<Map<String, dynamic>>> getLocalCalls() async {
    try {
      final key = await _getUserScopedKey();
      if (key == null) return [];
      final prefs = await SharedPreferences.getInstance();
      // Always drop the legacy shared global key if present
      if (prefs.containsKey(_kLegacyGlobalKey)) {
        await prefs.remove(_kLegacyGlobalKey);
      }
      final rawList = prefs.getStringList(key) ?? [];
      final List<Map<String, dynamic>> records = [];

      for (final raw in rawList) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            records.add(decoded);
          }
        } catch (_) {}
      }
      return records;
    } catch (e) {
      debugPrint('Error reading local call history: $e');
      return [];
    }
  }

  /// Merge remote call history with local records, removing duplicates and sorting newest first
  List<dynamic> mergeHistory(List<dynamic> remoteCalls, List<Map<String, dynamic>> localCalls) {
    final Map<String, dynamic> mergedMap = {};

    // First add local calls
    for (final loc in localCalls) {
      final key = loc['callId']?.toString().isNotEmpty == true
          ? loc['callId'].toString()
          : '${loc['expertName']}_${loc['createdAt']}';
      mergedMap[key] = loc;
    }

    // Then layer remote calls on top (remote is authoritative if present)
    for (final rem in remoteCalls) {
      if (rem is Map) {
        final key = (rem['callId'] ?? rem['id'])?.toString().isNotEmpty == true
            ? (rem['callId'] ?? rem['id']).toString()
            : '${rem['expertName']}_${rem['createdAt']}';

        final existing = mergedMap[key];
        if (existing is Map<String, dynamic>) {
          // Merge remote fields into existing local
          mergedMap[key] = {
            ...existing,
            ...Map<String, dynamic>.from(rem),
          };
        } else {
          mergedMap[key] = Map<String, dynamic>.from(rem);
        }
      }
    }

    final List<dynamic> list = mergedMap.values.toList();
    // Sort descending by createdAt
    list.sort((a, b) {
      final aDate = DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });

    return list;
  }

  /// Remove a single call record from the current user's local cache
  Future<void> deleteLocalCall(String callId) async {
    try {
      final key = await _getUserScopedKey();
      if (key == null || callId.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(key) ?? [];
      final List<String> kept = [];

      for (final raw in rawList) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final rCallId = decoded['callId']?.toString() ?? '';
            final rId = decoded['id']?.toString() ?? '';
            if (rCallId == callId || rId == callId) {
              continue;
            }
          }
          kept.add(raw);
        } catch (_) {
          kept.add(raw);
        }
      }
      await prefs.setStringList(key, kept);
    } catch (e) {
      debugPrint('Error deleting local call history: $e');
    }
  }

  /// Clear all locally cached call records for the current user
  Future<void> clearLocalCalls() async {
    try {
      final key = await _getUserScopedKey();
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      debugPrint('Error clearing local call history: $e');
    }
  }
}
