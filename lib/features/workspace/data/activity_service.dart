import 'package:supabase_flutter/supabase_flutter.dart';

class ActivityService {
  ActivityService._();

  static final SupabaseClient _client = Supabase.instance.client;

  /// Fire-and-forget on purpose: a failed activity log entry should
  /// never block or roll back the real action (task created, file
  /// uploaded...) that triggered it.
  static Future<void> log({
    required String projectId,
    required String actionType,
    required String description,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    try {
      await _client.from('project_activity').insert({
        'project_id': projectId,
        'actor_id': user.id,
        'action_type': actionType,
        'description': description,
      });
    } catch (_) {
      // Best-effort — the journal missing one entry is much better
      // than the real action failing because logging did.
    }
  }

  static Future<List<Map<String, dynamic>>> getActivity(
    String projectId, {
    int limit = 50,
  }) async {
    final response = await _client
        .from('project_activity')
        .select('id, actor_id, action_type, description, created_at')
        .eq('project_id', projectId)
        .order('created_at', ascending: false)
        .limit(limit);

    final entries = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    await _attachActors(entries);

    return entries;
  }

  static Future<void> _attachActors(
    List<Map<String, dynamic>> entries,
  ) async {
    final actorIds = entries
        .map((entry) => entry['actor_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    if (actorIds.isEmpty) {
      return;
    }

    final response = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', actorIds);

    final byId = <String, Map<String, dynamic>>{
      for (final profile in (response as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    for (final entry in entries) {
      final actorId = entry['actor_id'] as String?;

      if (actorId != null) {
        entry['actor'] = byId[actorId];
      }
    }
  }
}
