import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class ProjectMediaService {
  ProjectMediaService._();

  static final SupabaseClient _client = Supabase.instance.client;
  static const String _bucket = 'project-media';

  static Future<String> uploadProjectMedia({
    required String projectId,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Utilisateur non connecté.');

    final safeFileName = _sanitizeFileName(fileName);
    final extension = _extensionFor(mimeType, safeFileName);
    final base = safeFileName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final path = '${user.id}/$projectId/${DateTime.now().microsecondsSinceEpoch}_${base}.$extension';

    await _client.storage.from(_bucket).uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mimeType, upsert: false),
    );
    return path;
  }

  static Future<String> uploadProjectImage({
    required String projectId,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) => uploadProjectMedia(
        projectId: projectId,
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      );

  static Future<Map<String, dynamic>> createProjectMedia({
    required String projectId,
    required String storagePath,
    required String mimeType,
    required int fileSizeBytes,
    int? width,
    int? height,
    double? durationSeconds,
    int sortOrder = 0,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Utilisateur non connecté.');

    final response = await _client.from('project_media').insert({
      'project_id': projectId,
      'uploaded_by': user.id,
      'storage_path': storagePath,
      'media_type': mimeType.startsWith('video/') ? 'video' : 'image',
      'mime_type': mimeType,
      'file_size_bytes': fileSizeBytes,
      'width': width,
      'height': height,
      'duration_seconds': durationSeconds,
      'sort_order': sortOrder,
    }).select().single();
    return Map<String, dynamic>.from(response);
  }

  static Future<List<Map<String, dynamic>>> getProjectMedia(String projectId) async {
    final response = await _client.from('project_media').select().eq('project_id', projectId).order('sort_order').order('created_at', ascending: false);
    return (response as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static String getPublicUrl(String storagePath) => _client.storage.from(_bucket).getPublicUrl(storagePath);

  static Future<String> createSignedUrl({required String storagePath, int expiresIn = 3600}) =>
      _client.storage.from(_bucket).createSignedUrl(storagePath, expiresIn);

  static Future<void> deleteStorageFile({required String storagePath}) => _client.storage.from(_bucket).remove([storagePath]);

  static Future<void> deleteProjectMedia({required String mediaId}) => _client.from('project_media').delete().eq('id', mediaId);

  static String _extensionFor(String mimeType, String fileName) {
    final existing = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(fileName)?.group(1);
    if (existing != null) return existing.toLowerCase();
    if (mimeType == 'video/mp4') return 'mp4';
    if (mimeType == 'video/quicktime') return 'mov';
    if (mimeType == 'image/png') return 'png';
    if (mimeType == 'image/webp') return 'webp';
    return 'jpg';
  }

  static String _sanitizeFileName(String fileName) {
    final normalized = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return normalized.isEmpty ? 'media' : normalized;
  }
}
