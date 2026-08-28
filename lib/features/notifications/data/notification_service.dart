import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/network_resilience.dart';

class NotificationService {
  NotificationService._();

  static final SupabaseClient _client = Supabase.instance.client;
  static const String _cachePrefix = 'tchaka.notifications.v2.';

  static String? get _userId => _client.auth.currentUser?.id;

  static String get _cacheKey => '$_cachePrefix${_userId ?? 'signed-out'}';

  static Future<List<Map<String, dynamic>>> getNotifications({
    int limit = 30,
    int offset = 0,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) return [];

    try {
      final response = await NetworkResilience.retry(() => _client
          .from('notifications')
          .select(
            'id, actor_id, type, title, body, entity_type, entity_id, '
            'is_read, created_at, read_at',
          )
          .eq('recipient_id', user.id)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1));

      final notifications = (response as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      await _attachActors(notifications);
      if (offset == 0) await _writeCache(notifications);
      return notifications;
    } catch (_) {
      if (offset == 0) {
        final cached = await _readCache();
        if (cached.isNotEmpty) return cached.take(limit).toList();
      }
      rethrow;
    }
  }

  static Stream<List<Map<String, dynamic>>> watchNotifications() {
    final userId = _userId;
    if (userId == null) return const Stream.empty();

    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((row) => Map<String, dynamic>.from(row))
            .toList());
  }

  static Future<void> _attachActors(
    List<Map<String, dynamic>> notifications,
  ) async {
    final actorIds = notifications
        .map((notification) => notification['actor_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    if (actorIds.isEmpty) return;

    try {
      final response = await _client
          .from('public_profiles')
          .select('id, username, full_name, avatar_url')
          .inFilter('id', actorIds);

      final actorsById = <String, Map<String, dynamic>>{
        for (final actor in (response as List<dynamic>))
          (actor as Map)['id'] as String: Map<String, dynamic>.from(actor),
      };

      for (final notification in notifications) {
        final actorId = notification['actor_id'] as String?;
        if (actorId != null) notification['actor'] = actorsById[actorId];
      }
    } catch (_) {
      // Actor enrichment is optional. The notification itself remains usable.
    }
  }

  static Future<int> getUnreadCount() async {
    final user = _client.auth.currentUser;
    if (user == null) return 0;

    try {
      final response = await NetworkResilience.retry(() => _client
          .from('notifications')
          .select('id')
          .eq('recipient_id', user.id)
          .eq('is_read', false));
      return (response as List<dynamic>).length;
    } catch (_) {
      final cached = await _readCache();
      return cached.where((n) => n['is_read'] != true).length;
    }
  }

  static Future<void> markAsRead(String notificationId) async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    await NetworkResilience.retry(() => _client
        .from('notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toIso8601String(),
        })
        .eq('id', notificationId)
        .eq('recipient_id', user.id));

    await _updateCachedRead(notificationId);
  }

  static Future<void> markAllAsRead() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    await NetworkResilience.retry(() => _client
        .from('notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toIso8601String(),
        })
        .eq('recipient_id', user.id)
        .eq('is_read', false));

    final cached = await _readCache();
    for (final notification in cached) notification['is_read'] = true;
    await _writeCache(cached);
  }

  static Future<void> deleteNotification(String notificationId) async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    await NetworkResilience.retry(() => _client
        .from('notifications')
        .delete()
        .eq('id', notificationId)
        .eq('recipient_id', user.id));

    final cached = await _readCache();
    cached.removeWhere((n) => n['id']?.toString() == notificationId);
    await _writeCache(cached);
  }

  static Future<void> _writeCache(
    List<Map<String, dynamic>> notifications,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sanitized = notifications.take(100).map((item) {
        final copy = Map<String, dynamic>.from(item);
        copy.remove('actor');
        return copy;
      }).toList();
      await prefs.setString(_cacheKey, jsonEncode(sanitized));
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _updateCachedRead(String id) async {
    final cached = await _readCache();
    for (final notification in cached) {
      if (notification['id']?.toString() == id) {
        notification['is_read'] = true;
        notification['read_at'] = DateTime.now().toIso8601String();
      }
    }
    await _writeCache(cached);
  }
}
