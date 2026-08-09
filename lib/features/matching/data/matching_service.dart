import 'package:supabase_flutter/supabase_flutter.dart';

/// Wraps two matching engines that already exist in Supabase (migrations
/// 030/031/036) but had no Dart caller anywhere in the app: talent → project
/// ("what should I work on?") and project → talent ("who should I invite?").
/// Nothing here recomputes the score — it's already weighted server-side by
/// skill match, required-skill match, proficiency, reputation, location.
class MatchingService {
  MatchingService._();

  static final SupabaseClient _client = Supabase.instance.client;

  /// Projects recommended for the current user, ranked by
  /// recommendation_score (skill overlap, required-skill overlap, likes,
  /// bookmarks, same-country bonus).
  static Future<List<Map<String, dynamic>>> getRecommendedProjects({
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _client.rpc(
      'recommend_projects',
      params: {
        'p_limit': limit,
        'p_offset': offset,
      },
    );

    return (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  /// Candidates recommended for [projectId], ranked by matching_score
  /// (skill overlap, required-skill overlap, proficiency, reputation,
  /// completed collaborations, verification, location). Only returns
  /// results for the project's creator or an active member — enforced by
  /// the RPC itself, not by this call.
  static Future<List<Map<String, dynamic>>> getProjectMatches(
    String projectId, {
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _client.rpc(
      'match_project_talents_enhanced',
      params: {
        'p_project_id': projectId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );

    return (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }
}
