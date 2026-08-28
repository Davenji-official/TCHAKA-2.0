import 'package:supabase_flutter/supabase_flutter.dart';

class ReputationService {
  ReputationService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  static Future<List<Map<String, dynamic>>> getReviewTargets(
    String projectId,
  ) async {
    final response = await _client.rpc(
      'get_project_review_targets',
      params: {'p_project_id': projectId},
    );

    return List<Map<String, dynamic>>.from(response as List);
  }

  static Future<void> submitReview({
    required String projectId,
    required String revieweeId,
    required int rating,
    String? comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError('La note doit être comprise entre 1 et 5.');
    }

    final cleanComment = comment?.trim();
    if (cleanComment != null && cleanComment.length > 2000) {
      throw ArgumentError('Le commentaire est trop long.');
    }

    await _client.rpc(
      'submit_collaboration_review',
      params: {
        'p_project_id': projectId,
        'p_reviewee_id': revieweeId,
        'p_rating': rating,
        'p_comment': cleanComment?.isEmpty == true ? null : cleanComment,
      },
    );
  }

  static Future<Map<String, dynamic>> getProfileReputation(
    String profileId,
  ) async {
    final response = await _client.rpc(
      'get_profile_reputation',
      params: {'p_profile_id': profileId},
    );

    if (response is List && response.isNotEmpty) {
      return Map<String, dynamic>.from(response.first as Map);
    }

    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }

    return {
      'profile_id': profileId,
      'average_rating': 0,
      'total_reviews': 0,
      'reputation_score': 0,
    };
  }
}
