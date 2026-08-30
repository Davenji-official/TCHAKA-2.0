import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/network_resilience.dart';

class NotificationService {
  NotificationService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static const String _cachePrefix = 'tchaka.notifications.v2.';

  static String? get _userId => _client.auth.currentUser?.id;

  static String get _cacheKey =>
      '$_cachePrefix${_userId ?? 'signed-out'}';

  /// Retrieves notifications for the currently authenticated user.
  ///
  /// Results are cached locally when the first page is successfully loaded.
  /// If the network request fails, the cached first page is returned.
  static Future<List<Map<String, dynamic>>> getNotifications({
    int limit = 30,
    int offset = 0,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return [];
    }

    try {
      final response = await NetworkResilience.retry(
        () => _client
            .from('notifications')
            .select(
              'id, actor_id, type, title, body, entity_type, entity_id, '
              'is_read, created_at, read_at',
            )
            .eq('recipient_id', user.id)
            .order('created_at', ascending: false)
            .range(offset, offset + limit - 1),
      );

      final notifications = (response as List<dynamic>)
          .map(
            (item) => Map<String, dynamic>.from(item as Map),
          )
          .toList();

      await _attachActors(notifications);

      if (offset == 0) {
        await _writeCache(notifications);
      }

      return notifications;
    } catch (_) {
      if (offset == 0) {
        final cached = await _readCache();

        if (cached.isNotEmpty) {
          return cached.take(limit).toList();
        }
      }

      rethrow;
    }
  }

  /// Watches the current user's notifications in real time.
  /// Realtime stream of the signed-in user's notifications.
  ///
  /// Supabase Realtime is filtered by recipient_id and the final list is
  /// enriched with actor profiles. The UI should merge this stream with its
  /// paginated snapshot rather than treating the stream as the sole source.
  static Stream<List<Map<String, dynamic>>> watchNotifications() {
    final userId = _userId;
    if (userId == null) return const Stream.empty();

    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', userId)
        .order('created_at', ascending: false)
        .map(
          (rows) => rows
              .map((row) => Map<String, dynamic>.from(row))
              .toList(),
        );
  }

  static Future<void> _attachActors(
    List<Map<String, dynamic>> notifications,
  ) async {
    final actorIds = notifications
        .map(
          (notification) => notification['actor_id'] as String?,
        )
        .whereType<String>()
        .toSet()
        .toList();

    if (actorIds.isEmpty) {
      return;
    }

    try {
      final response = await _client
          .from('public_profiles')
          .select('id, username, full_name, avatar_url')
          .inFilter('id', actorIds);

      final actorsById = <String, Map<String, dynamic>>{};

      for (final item in response as List<dynamic>) {
        if (item is! Map) {
          continue;
        }

        final actor = Map<String, dynamic>.from(item);
        final id = actor['id'];

        if (id is String && id.isNotEmpty) {
          actorsById[id] = actor;
        }
      }

      for (final notification in notifications) {
        final actorId = notification['actor_id'] as String?;

        if (actorId != null) {
          final actor = actorsById[actorId];

          if (actor != null) {
            notification['actor'] = actor;
          }
        }
      }
    } catch (_) {
      // Actor enrichment is optional.
      // The notification remains usable without it.
    }
  }

  /// Returns the number of unread notifications.
  static Future<int> getUnreadCount() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return 0;
    }

    try {
      final response = await NetworkResilience.retry(
        () => _client
            .from('notifications')
            .select('id')
            .eq('recipient_id', user.id)
            .eq('is_read', false),
      );

      return (response as List<dynamic>).length;
    } catch (_) {
      final cached = await _readCache();

      return cached
          .where(
            (notification) => notification['is_read'] != true,
          )
          .length;
    }
  }

  /// Marks one notification as read.
  static Future<void> markAsRead(
    String notificationId,
  ) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    final readAt = DateTime.now().toIso8601String();

    await NetworkResilience.retry(
      () => _client
          .from('notifications')
          .update({
            'is_read': true,
            'read_at': readAt,
          })
          .eq('id', notificationId)
          .eq('recipient_id', user.id),
    );

    await _updateCachedRead(
      notificationId,
      readAt: readAt,
    );
  }

  /// Marks all unread notifications as read.
  static Future<void> markAllAsRead() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    final readAt = DateTime.now().toIso8601String();

    await NetworkResilience.retry(
      () => _client
          .from('notifications')
          .update({
            'is_read': true,
            'read_at': readAt,
          })
          .eq('recipient_id', user.id)
          .eq('is_read', false),
    );

    final cached = await _readCache();

    for (final notification in cached) {
      notification['is_read'] = true;
      notification['read_at'] = readAt;
    }

    await _writeCache(cached);
  }

  /// Deletes one notification belonging to the current user.
  static Future<void> deleteNotification(
    String notificationId,
  ) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    await NetworkResilience.retry(
      () => _client
          .from('notifications')
          .delete()
          .eq('id', notificationId)
          .eq('recipient_id', user.id),
    );

    final cached = await _readCache();

    cached.removeWhere(
      (notification) =>
          notification['id']?.toString() == notificationId,
    );

    await _writeCache(cached);
  }

  /// Stores notifications locally for offline fallback.
  static Future<void> _writeCache(
    List<Map<String, dynamic>> notifications,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final sanitized = notifications
          .take(100)
          .map(
            (item) {
              final copy = Map<String, dynamic>.from(item);

              // Profile information is fetched from Supabase again when
              // the notification list is refreshed.
              copy.remove('actor');

              return copy;
            },
          )
          .toList();

      await prefs.setString(
        _cacheKey,
        jsonEncode(sanitized),
      );
    } catch (_) {
      // Cache failure must never break notifications.
    }
  }

  /// Reads the locally cached notifications.
  static Future<List<Map<String, dynamic>>> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final raw = prefs.getString(_cacheKey);

      if (raw == null) {
        return [];
      }

      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return [];
      }

      return decoded
          .whereType<Map>()
          .map(
            (item) => Map<String, dynamic>.from(item),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Updates the cached read state for one notification.
  static Future<void> _updateCachedRead(
    String id, {
    String? readAt,
  }) async {
    final cached = await _readCache();

    for (final notification in cached) {
      if (notification['id']?.toString() == id) {
        notification['is_read'] = true;
        notification['read_at'] =
            readAt ?? DateTime.now().toIso8601String();
      }
    }

    await _writeCache(cached);
  }
}
