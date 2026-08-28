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
    final row = await _client.from('blocked_users').select('blocked_id').eq('blocker_id', _userId).eq('blocked_id', userId).maybeSingle();
    return row != null;
  }

  static Future<void> blockUser(String userId) async {
    if (userId == _userId) throw PostgrestException(message: 'Impossible de vous bloquer vous-même.');
    await _client.from('blocked_users').upsert({'blocker_id': _userId, 'blocked_id': userId});
  }

  static Future<void> unblockUser(String userId) async {
    await _client.from('blocked_users').delete().eq('blocker_id', _userId).eq('blocked_id', userId);
  }

  static Future<List<Map<String, dynamic>>> getBlockedUsers() async {
    final rows = await _client.from('blocked_users').select('blocked_id, created_at').eq('blocker_id', _userId).order('created_at', ascending: false);
    final ids = (rows as List).map((e) => (e as Map)['blocked_id']).whereType<String>().toList();
    if (ids.isEmpty) return [];
    final profiles = await _client.from('profiles').select('id, username, full_name, avatar_url').inFilter('id', ids);
    final byId = <String, Map<String, dynamic>>{for (final p in (profiles as List)) (p as Map)['id'] as String: Map<String, dynamic>.from(p)};
    return ids.map((id) => {'blocked_id': id, 'profile': byId[id]}).toList();
  }

  static Future<String> report({
    String? profileId,
    String? projectId,
    String? commentId,
    String? messageId,
    required String reason,
    String? description,
  }) async {
    final result = await _client.rpc('submit_report', params: {
      'p_profile_id': profileId,
      'p_project_id': projectId,
      'p_comment_id': commentId,
      'p_message_id': messageId,
      'p_reason': reason,
      'p_description': description?.trim().isEmpty == true ? null : description?.trim(),
    });
    return result as String;
  }

  static Future<List<Map<String, dynamic>>> getMyReports() async {
    final rows = await _client.from('reports').select('id, reason, description, status, resolution_note, created_at, reviewed_at').eq('reporter_id', _userId).order('created_at', ascending: false).limit(100);
    return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> getAdminReports({String status = 'all'}) async {
    var query = _client.from('reports').select('id, reporter_id, reported_profile_id, reported_project_id, reported_comment_id, reported_message_id, reason, description, status, reviewed_by, reviewed_at, resolution_note, created_at');
    if (status != 'all') query = query.eq('status', status);
    final rows = await query.order('created_at', ascending: false).limit(200);
    return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> moderateReport({required String reportId, required String action, String? note}) async {
    await _client.rpc('moderate_report_action', params: {'p_report_id': reportId, 'p_action': action, 'p_note': note?.trim().isEmpty == true ? null : note?.trim()});
  }

  static Future<Map<String, dynamic>> getPrivacy() async {
    final row = await _client.from('profiles').select('privacy_level, notification_preferences').eq('id', _userId).single();
    return Map<String, dynamic>.from(row);
  }

  static Future<void> setPrivacy(String value) async {
    if (!{'public', 'limited', 'private'}.contains(value)) throw ArgumentError.value(value, 'value');
    await _client.from('profiles').update({'privacy_level': value, 'updated_at': DateTime.now().toIso8601String()}).eq('id', _userId);
  }

  static Future<void> setNotificationPreference(String key, bool enabled) async {
    final current = await getPrivacy();
    final raw = current['notification_preferences'];
    final prefs = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    prefs[key] = enabled;
    await _client.from('profiles').update({'notification_preferences': prefs, 'updated_at': DateTime.now().toIso8601String()}).eq('id', _userId);
  }

  static Future<void> deleteAccount() async {
    await _client.rpc('delete_my_account');
    await _client.auth.signOut();
  }
}
