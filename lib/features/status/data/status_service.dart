import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StatusService {
  StatusService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  /// Personal statuses from people the current user follows, plus their
  /// own — newest first, already-expired ones excluded server-side.
  /// The caller groups these by author for the stories bar.
  static Future<List<Map<String, dynamic>>> getFeedStatuses() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return [];
    }

    final follows = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', user.id);

    final authorIds = <String>{
      user.id,
      ...(follows as List<dynamic>).map(
        (row) => (row as Map)['following_id'] as String,
      ),
    }.toList();

    final response = await _client
        .from('statuses')
        .select(
          'id, author_id, media_url, media_type, caption, '
          'created_at, expires_at, repost_of_status_id',
        )
        .isFilter('project_id', null)
        .inFilter('author_id', authorIds)
        .gt('expires_at', DateTime.now().toIso8601String())
        .order('created_at', ascending: false);

    final statuses = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    await _enrich(statuses);

    return statuses;
  }

  /// Statuses posted inside a project's collaboration space.
  static Future<List<Map<String, dynamic>>> getProjectStatuses(
    String projectId,
  ) async {
    final response = await _client
        .from('statuses')
        .select(
          'id, author_id, media_url, media_type, caption, '
          'created_at, expires_at, repost_of_status_id',
        )
        .eq('project_id', projectId)
        .gt('expires_at', DateTime.now().toIso8601String())
        .order('created_at', ascending: false);

    final statuses = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    await _enrich(statuses);

    return statuses;
  }

  static Future<void> _enrich(List<Map<String, dynamic>> statuses) async {
    if (statuses.isEmpty) {
      return;
    }

    final me = currentUserId;

    final ids = statuses.map((s) => s['id'] as String).toList();
    final authorIds = statuses
        .map((s) => s['author_id'] as String)
        .toSet()
        .toList();

    final repostOriginalIds = statuses
        .map((s) => s['repost_of_status_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    Map<String, Map<String, dynamic>> originalAuthorsById = {};

    if (repostOriginalIds.isNotEmpty) {
      final originals = await _client
          .from('statuses')
          .select('id, author_id')
          .inFilter('id', repostOriginalIds);

      final originalAuthorIds = (originals as List<dynamic>)
          .map((row) => (row as Map)['author_id'] as String)
          .toSet()
          .toList();

      if (originalAuthorIds.isNotEmpty) {
        final originalAuthorProfiles = await _client
            .from('public_profiles')
            .select('id, username, full_name')
            .inFilter('id', originalAuthorIds);

        final profilesByAuthorId = <String, Map<String, dynamic>>{
          for (final profile in (originalAuthorProfiles as List<dynamic>))
            (profile as Map)['id'] as String: Map<String, dynamic>.from(
              profile,
            ),
        };

        originalAuthorsById = {
          for (final row in originals)
            (row as Map)['id'] as String:
                profilesByAuthorId[(row)['author_id']] ?? {},
        };
      }
    }

    final profilesResponse = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', authorIds);

    final profilesById = <String, Map<String, dynamic>>{
      for (final profile in (profilesResponse as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    final likesResponse = await _client
        .from('status_likes')
        .select('status_id, profile_id')
        .inFilter('status_id', ids);

    final likeCounts = <String, int>{};
    final likedByMe = <String>{};

    for (final row in (likesResponse as List<dynamic>)) {
      final map = row as Map;
      final statusId = map['status_id'] as String;
      likeCounts[statusId] = (likeCounts[statusId] ?? 0) + 1;

      if (me != null && map['profile_id'] == me) {
        likedByMe.add(statusId);
      }
    }

    var viewedByMe = <String>{};

    if (me != null) {
      final viewsResponse = await _client
          .from('status_views')
          .select('status_id')
          .eq('viewer_id', me)
          .inFilter('status_id', ids);

      viewedByMe = (viewsResponse as List<dynamic>)
          .map((row) => (row as Map)['status_id'] as String)
          .toSet();
    }

    for (final status in statuses) {
      final id = status['id'] as String;
      status['author'] = profilesById[status['author_id']];
      status['like_count'] = likeCounts[id] ?? 0;
      status['liked_by_me'] = likedByMe.contains(id);
      status['viewed_by_me'] = viewedByMe.contains(id);

      final repostOfId = status['repost_of_status_id'] as String?;
      if (repostOfId != null) {
        status['repost_of_author'] = originalAuthorsById[repostOfId];
      }
    }
  }

  static Future<String> createStatus({
    required XFile media,
    required String mediaType,
    String? caption,
    String? projectId,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException('Utilisateur non authentifié.');
    }

    final extension = mediaType == 'video' ? 'mp4' : 'jpg';
    final path =
        '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';

    final bytes = await media.readAsBytes();

    await _client.storage
        .from('status-media')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: mediaType == 'video' ? 'video/mp4' : 'image/jpeg',
          ),
        );

    final publicUrl = _client.storage
        .from('status-media')
        .getPublicUrl(path);

    final response = await _client
        .from('statuses')
        .insert({
          'author_id': user.id,
          if (projectId != null) 'project_id': projectId,
          'media_url': publicUrl,
          'media_type': mediaType,
          if (caption?.trim().isNotEmpty == true)
            'caption': caption!.trim(),
        })
        .select('id')
        .single();

    return response['id'] as String;
  }

  /// Reposts an existing status to the current user's own story.
  /// Copies the media/caption rather than referencing it live, so the
  /// repost keeps working even after the original expires — each copy
  /// runs its own independent 24h clock.
  static Future<String> repostStatus(Map<String, dynamic> original) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException('Utilisateur non authentifié.');
    }

    final response = await _client
        .from('statuses')
        .insert({
          'author_id': user.id,
          'media_url': original['media_url'],
          'media_type': original['media_type'],
          if (original['caption'] != null) 'caption': original['caption'],
          'repost_of_status_id':
              original['repost_of_status_id'] ?? original['id'],
        })
        .select('id')
        .single();

    return response['id'] as String;
  }

  static Future<void> markViewed(String statusId) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    await _client.from('status_views').upsert({
      'status_id': statusId,
      'viewer_id': user.id,
    });
  }

  static Future<bool> toggleLike(String statusId) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return false;
    }

    final existing = await _client
        .from('status_likes')
        .select('status_id')
        .eq('status_id', statusId)
        .eq('profile_id', user.id)
        .maybeSingle();

    if (existing != null) {
      await _client
          .from('status_likes')
          .delete()
          .eq('status_id', statusId)
          .eq('profile_id', user.id);

      return false;
    }

    await _client.from('status_likes').insert({
      'status_id': statusId,
      'profile_id': user.id,
    });

    return true;
  }

  static Future<void> deleteStatus(String statusId) async {
    await _client.from('statuses').delete().eq('id', statusId);
  }

  static Future<List<Map<String, dynamic>>> getViewers(
    String statusId,
  ) async {
    final response = await _client
        .from('status_views')
        .select('viewer_id, viewed_at')
        .eq('status_id', statusId)
        .order('viewed_at', ascending: false);

    final rows = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    final viewerIds = rows.map((row) => row['viewer_id'] as String).toList();

    if (viewerIds.isEmpty) {
      return rows;
    }

    final profiles = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', viewerIds);

    final byId = <String, Map<String, dynamic>>{
      for (final profile in (profiles as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    for (final row in rows) {
      row['profile'] = byId[row['viewer_id']];
    }

    return rows;
  }
  static Future<List<Map<String, dynamic>>> getComments(
    String statusId,
  ) async {
    final response = await _client
        .from('status_comments')
        .select('id, author_id, content, created_at')
        .eq('status_id', statusId)
        .order('created_at', ascending: true);

    final comments = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    if (comments.isEmpty) {
      return comments;
    }

    final authorIds = comments
        .map((comment) => comment['author_id'] as String)
        .toSet()
        .toList();

    final profiles = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', authorIds);

    final byId = <String, Map<String, dynamic>>{
      for (final profile in (profiles as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    for (final comment in comments) {
      comment['author'] = byId[comment['author_id']];
    }

    return comments;
  }

  static Future<void> addComment({
    required String statusId,
    required String content,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException('Utilisateur non authentifié.');
    }

    final trimmed = content.trim();

    if (trimmed.isEmpty) {
      return;
    }

    await _client.from('status_comments').insert({
      'status_id': statusId,
      'author_id': user.id,
      'content': trimmed,
    });
  }

  static Future<void> deleteComment(String commentId) async {
    await _client.from('status_comments').delete().eq('id', commentId);
  }
}
