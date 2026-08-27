import 'package:supabase_flutter/supabase_flutter.dart';

class SafetyService {
  SafetyService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthException('Utilisateur non authentifié.');
    return id;
  }

  static Future<bool> isBlocked(String userId) async {
    final row = await _client
        .from('blocked_users')
        .select('blocked_id')
        .eq('blocker_id', _userId)
        .eq('blocked_id', userId)
        .maybeSingle();
    return row != null;
  }

  static Future<void> blockUser(String userId) async {
    if (userId == _userId) throw PostgrestException(message: 'Impossible de vous bloquer vous-même.');
    await _client.from('blocked_users').upsert({
      'blocker_id': _userId,
      'blocked_id': userId,
    });
  }

  static Future<void> unblockUser(String userId) async {
    await _client
        .from('blocked_users')
        .delete()
        .eq('blocker_id', _userId)
        .eq('blocked_id', userId);
  }

  static Future<List<Map<String, dynamic>>> getBlockedUsers() async {
    final rows = await _client
        .from('blocked_users')
        .select('blocked_id, created_at')
        .eq('blocker_id', _userId)
        .order('created_at', ascending: false);

    final ids = (rows as List)
        .map((e) => (e as Map)['blocked_id'])
        .whereType<String>()
        .toList();

    if (ids.isEmpty) return [];

    final profiles = await _client
        .from('profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', ids);

    final byId = <String, Map<String, dynamic>>{
      for (final p in (profiles as List))
        (p as Map)['id'] as String: Map<String, dynamic>.from(p),
    };

    return ids.map((id) => {
      'blocked_id': id,
      'profile': byId[id],
    }).toList();
  }

  static Future<void> report({
    String? profileId,
    String? projectId,
    String? commentId,
    String? messageId,
    required String reason,
    String? description,
  }) async {
    final targets = [profileId, projectId, commentId, messageId]
        .where((value) => value != null && value.isNotEmpty)
        .length;
    if (targets != 1) {
      throw PostgrestException(message: 'Un seul contenu peut être signalé à la fois.');
    }

    await _client.from('reports').insert({
      'reporter_id': _userId,
      if (profileId != null) 'reported_profile_id': profileId,
      if (projectId != null) 'reported_project_id': projectId,
      if (commentId != null) 'reported_comment_id': commentId,
      if (messageId != null) 'reported_message_id': messageId,
      'reason': reason,
      if (description?.trim().isNotEmpty == true) 'description': description!.trim(),
    });
  }

  static Future<Map<String, dynamic>> getPrivacy() async {
    final row = await _client
        .from('profiles')
        .select('privacy_level, notification_preferences')
        .eq('id', _userId)
        .single();
    return Map<String, dynamic>.from(row);
  }

  static Future<void> setPrivacy(String value) async {
    if (!{'public', 'limited', 'private'}.contains(value)) {
      throw ArgumentError.value(value, 'value');
    }
    await _client.from('profiles').update({
      'privacy_level': value,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', _userId);
  }

  static Future<void> setNotificationPreference(String key, bool enabled) async {
    final current = await getPrivacy();
    final raw = current['notification_preferences'];
    final prefs = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    prefs[key] = enabled;
    await _client.from('profiles').update({
      'notification_preferences': prefs,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', _userId);
  }

  static Future<void> deleteAccount() async {
    await _client.rpc('delete_my_account');
    await _client.auth.signOut();
  }
}
