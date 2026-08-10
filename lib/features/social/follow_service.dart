// lib/features/social/follow_service.dart

import 'package:supabase_flutter/supabase_flutter.dart';

class FollowService {
  final SupabaseClient client = Supabase.instance.client;

  Future<void> follow(String targetId) async {
    final user = client.auth.currentUser;
    if (user == null) throw Exception('AUTH_REQUIRED');
    if (user.id == targetId) throw Exception('CANNOT_FOLLOW_SELF');

    final res = await client.from('follows').insert({
      'follower_id': user.id,
      'following_id': targetId,
    }).execute();

    if (res.error != null) throw Exception(res.error!.message);
  }

  Future<void> unfollow(String targetId) async {
    final user = client.auth.currentUser;
    if (user == null) throw Exception('AUTH_REQUIRED');
    final res = await client.from('follows').delete().match({
      'follower_id': user.id,
      'following_id': targetId,
    }).execute();

    if (res.error != null) throw Exception(res.error!.message);
  }

  Future<List<Map<String, dynamic>>> getFollowers(String userId, {int limit = 50, int offset = 0}) async {
    final res = await client.from('follows').select('follower_id, created_at')
      .eq('following_id', userId)
      .order('created_at', ascending: false)
      .limit(limit)
      .offset(offset)
      .execute();
    if (res.error != null) throw Exception(res.error!.message);
    return List<Map<String, dynamic>>.from(res.data ?? []);
  }

  Future<List<Map<String, dynamic>>> getFollowing(String userId, {int limit = 50, int offset = 0}) async {
    final res = await client.from('follows').select('following_id, created_at')
      .eq('follower_id', userId)
      .order('created_at', ascending: false)
      .limit(limit)
      .offset(offset)
      .execute();
    if (res.error != null) throw Exception(res.error!.message);
    return List<Map<String, dynamic>>.from(res.data ?? []);
  }
}
