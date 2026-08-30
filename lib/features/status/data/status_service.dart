import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StatusService {
  StatusService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  /// Retourne les statuts des personnes suivies + les statuts de l'utilisateur.
  /// Les statuts expirés sont exclus côté serveur.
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

    if (authorIds.isEmpty) {
      return [];
    }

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
        .map(
          (item) => Map<String, dynamic>.from(item as Map),
        )
        .toList();

    await _enrich(statuses);

    return statuses;
  }

  /// Retourne les statuts publiés dans l'espace de collaboration d'un projet.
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
        .map(
          (item) => Map<String, dynamic>.from(item as Map),
        )
        .toList();

    await _enrich(statuses);

    return statuses;
  }

  /// Retourne les Shorts publics et permanents.
  ///
  /// Les Shorts utilisent la table `statuses` avec `is_short = true`.
  /// Ils ne sont donc pas limités à 24 heures comme les stories.
  static Future<List<Map<String, dynamic>>> getShorts({
    int limit = 10,
    int offset = 0,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    final safeOffset = offset < 0 ? 0 : offset;

    final response = await _client
        .from('statuses')
        .select(
          'id, author_id, media_url, media_type, caption, '
          'created_at, expires_at, repost_of_status_id, is_short, media_storage_path',
        )
        .eq('is_short', true)
        .order('created_at', ascending: false)
        .range(
          safeOffset,
          safeOffset + safeLimit - 1,
        );

    final shorts = (response as List<dynamic>)
        .map(
          (item) => Map<String, dynamic>.from(item as Map),
        )
        .toList();

    await _enrich(shorts);

    return shorts;
  }

  /// Enrichit les statuts avec :
  /// - profil de l'auteur
  /// - nombre de likes
  /// - like de l'utilisateur courant
  /// - statut vu/non vu
  /// - auteur du statut original en cas de repost.
  static Future<void> _enrich(
    List<Map<String, dynamic>> statuses,
  ) async {
    if (statuses.isEmpty) {
      return;
    }

    final me = currentUserId;

    final ids = statuses
        .map((s) => s['id'])
        .whereType<String>()
        .toList();

    final authorIds = statuses
        .map((s) => s['author_id'])
        .whereType<String>()
        .toSet()
        .toList();

    if (ids.isEmpty) {
      return;
    }

    final repostOriginalIds = statuses
        .map((s) => s['repost_of_status_id'])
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
          .map(
            (row) => (row as Map)['author_id'] as String,
          )
          .toSet()
          .toList();

      if (originalAuthorIds.isNotEmpty) {
        final originalAuthorProfiles = await _client
            .from('public_profiles')
            .select('id, username, full_name, avatar_url')
            .inFilter('id', originalAuthorIds);

        final profilesByAuthorId =
            <String, Map<String, dynamic>>{
          for (final profile
              in (originalAuthorProfiles as List<dynamic>))
            (profile as Map)['id'] as String:
                Map<String, dynamic>.from(profile),
        };

        originalAuthorsById = {
          for (final row in originals)
            (row as Map)['id'] as String:
                profilesByAuthorId[row['author_id']] ?? {},
        };
      }
    }

    if (authorIds.isNotEmpty) {
      final profilesResponse = await _client
          .from('public_profiles')
          .select(
            'id, username, full_name, avatar_url',
          )
          .inFilter('id', authorIds);

      final profilesById =
          <String, Map<String, dynamic>>{
        for (final profile
            in (profilesResponse as List<dynamic>))
          (profile as Map)['id'] as String:
              Map<String, dynamic>.from(profile),
      };

      for (final status in statuses) {
        final authorId = status['author_id'];

        if (authorId is String) {
          status['author'] = profilesById[authorId];
        }
      }
    }

    final likesResponse = await _client
        .from('status_likes')
        .select('status_id, profile_id')
        .inFilter('status_id', ids);

    final likeCounts = <String, int>{};
    final likedByMe = <String>{};

    for (final row in (likesResponse as List<dynamic>)) {
      final map = row as Map;

      final statusId = map['status_id'];

      if (statusId is! String) {
        continue;
      }

      likeCounts[statusId] =
          (likeCounts[statusId] ?? 0) + 1;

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
          .map(
            (row) => (row as Map)['status_id'],
          )
          .whereType<String>()
          .toSet();
    }

    for (final status in statuses) {
      final id = status['id'];

      if (id is! String) {
        continue;
      }

      status['like_count'] = likeCounts[id] ?? 0;
      status['liked_by_me'] = likedByMe.contains(id);
      status['viewed_by_me'] = viewedByMe.contains(id);

      final repostOfId =
          status['repost_of_status_id'];

      if (repostOfId is String) {
        status['repost_of_author'] =
            originalAuthorsById[repostOfId];
      }
    }
  }

  /// Crée un nouveau statut.
  static Future<String> createStatus({
    required XFile media,
    required String mediaType,
    String? caption,
    String? projectId,
    bool isShort = false,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException(
        'Utilisateur non authentifié.',
      );
    }

    final normalizedType = mediaType.trim().toLowerCase();
    if (normalizedType != 'image' && normalizedType != 'video') {
      throw ArgumentError('Type de média invalide.');
    }

    final bytes = await media.readAsBytes();
    _validateMedia(bytes.length, normalizedType);

    final extension = normalizedType == 'video' ? 'mp4' : 'jpg';
    final path =
        '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';

    final contentType = normalizedType == 'video'
        ? 'video/mp4'
        : 'image/jpeg';

    await _client.storage.from('status-media').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );

    final publicUrl = _client.storage
        .from('status-media')
        .getPublicUrl(path);

    try {
      final response = await _client
        .from('statuses')
        .insert({
          'author_id': user.id,
          if (projectId != null)
            'project_id': projectId,
          'media_url': publicUrl,
          'media_storage_path': path,
          'media_type': normalizedType,
          if (isShort) ...{
            'is_short': true,
            'expires_at': DateTime.utc(2099, 12, 31).toIso8601String(),
          },
          if (caption?.trim().isNotEmpty == true)
            'caption': caption!.trim(),
        })
        .select('id')
        .single();

      return response['id'] as String;
    } catch (error) {
      try {
        await _client.storage.from('status-media').remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  static void _validateMedia(int sizeBytes, String mediaType) {
    const maxBytes = 100 * 1024 * 1024;
    if (sizeBytes <= 0 || sizeBytes > maxBytes) {
      throw ArgumentError('La taille du média doit être comprise entre 1 octet et 100 Mo.');
    }
    if (mediaType == 'video' && sizeBytes > maxBytes) {
      throw ArgumentError('Vidéo trop volumineuse.');
    }
  }

  /// Reposte un statut existant dans le statut de l'utilisateur.
  static Future<String> repostStatus(
    Map<String, dynamic> original,
  ) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException(
        'Utilisateur non authentifié.',
      );
    }

    final originalId = original['repost_of_status_id'] ??
        original['id'];

    final response = await _client
        .from('statuses')
        .insert({
          'author_id': user.id,
          'media_url': original['media_url'],
          'media_type': original['media_type'],
          if (original['caption'] != null)
            'caption': original['caption'],
          if (originalId is String)
            'repost_of_status_id': originalId,
          if (original['is_short'] == true) ...{
            'is_short': true,
            'expires_at': DateTime.utc(2099, 12, 31).toIso8601String(),
          },
        })
        .select('id')
        .single();

    return response['id'] as String;
  }

  /// Marque un statut comme vu.
  static Future<void> markViewed(
    String statusId,
  ) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return;
    }

    await _client.from('status_views').upsert({
      'status_id': statusId,
      'viewer_id': user.id,
    });
  }

  /// Active/désactive le like d'un statut.
  static Future<bool> toggleLike(
    String statusId,
  ) async {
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

  /// Supprime un statut.
  static Future<void> deleteStatus(
    String statusId,
  ) async {
    final row = await _client
        .from('statuses')
        .select('media_storage_path')
        .eq('id', statusId)
        .maybeSingle();

    await _client.from('statuses').delete().eq('id', statusId);

    final path = row?['media_storage_path']?.toString();
    if (path != null && path.isNotEmpty) {
      try {
        await _client.storage.from('status-media').remove([path]);
      } catch (_) {}
    }
  }

  /// Retourne les personnes ayant vu un statut.
  static Future<List<Map<String, dynamic>>> getViewers(
    String statusId,
  ) async {
    final response = await _client
        .from('status_views')
        .select('viewer_id, viewed_at')
        .eq('status_id', statusId)
        .order('viewed_at', ascending: false);

    final rows = (response as List<dynamic>)
        .map(
          (item) => Map<String, dynamic>.from(item as Map),
        )
        .toList();

    final viewerIds = rows
        .map((row) => row['viewer_id'])
        .whereType<String>()
        .toList();

    if (viewerIds.isEmpty) {
      return rows;
    }

    final profiles = await _client
        .from('public_profiles')
        .select(
          'id, username, full_name, avatar_url',
        )
        .inFilter('id', viewerIds);

    final byId =
        <String, Map<String, dynamic>>{
      for (final profile
          in (profiles as List<dynamic>))
        (profile as Map)['id'] as String:
            Map<String, dynamic>.from(profile),
    };

    for (final row in rows) {
      final viewerId = row['viewer_id'];

      if (viewerId is String) {
        row['profile'] = byId[viewerId];
      }
    }

    return rows;
  }

  /// Retourne les commentaires d'un statut.
  static Future<List<Map<String, dynamic>>> getComments(
    String statusId,
  ) async {
    final response = await _client
        .from('status_comments')
        .select(
          'id, author_id, content, created_at',
        )
        .eq('status_id', statusId)
        .order(
          'created_at',
          ascending: true,
        );

    final comments = (response as List<dynamic>)
        .map(
          (item) => Map<String, dynamic>.from(item as Map),
        )
        .toList();

    if (comments.isEmpty) {
      return comments;
    }

    final authorIds = comments
        .map((comment) => comment['author_id'])
        .whereType<String>()
        .toSet()
        .toList();

    if (authorIds.isEmpty) {
      return comments;
    }

    final profiles = await _client
        .from('public_profiles')
        .select(
          'id, username, full_name, avatar_url',
        )
        .inFilter('id', authorIds);

    final byId =
        <String, Map<String, dynamic>>{
      for (final profile
          in (profiles as List<dynamic>))
        (profile as Map)['id'] as String:
            Map<String, dynamic>.from(profile),
    };

    for (final comment in comments) {
      final authorId = comment['author_id'];

      if (authorId is String) {
        comment['author'] = byId[authorId];
      }
    }

    return comments;
  }

  /// Ajoute un commentaire.
  static Future<void> addComment({
    required String statusId,
    required String content,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException(
        'Utilisateur non authentifié.',
      );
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

  /// Supprime un commentaire.
  static Future<void> deleteComment(
    String commentId,
  ) async {
    await _client
        .from('status_comments')
        .delete()
        .eq('id', commentId);
  }
}
