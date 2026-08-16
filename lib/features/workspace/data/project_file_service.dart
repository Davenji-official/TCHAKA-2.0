import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'activity_service.dart';

class ProjectFileService {
  ProjectFileService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static const _bucket = 'project-files';

  static Future<List<Map<String, dynamic>>> listFiles(
    String projectId,
  ) async {
    final response = await _client
        .from('project_files')
        .select(
          'id, storage_path, file_name, mime_type, file_size_bytes, '
          'uploaded_by, created_at',
        )
        .eq('project_id', projectId)
        .order('created_at', ascending: false);

    final files = (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    await _attachUploaders(files);

    return files;
  }

  static Future<void> _attachUploaders(
    List<Map<String, dynamic>> files,
  ) async {
    final uploaderIds = files
        .map((file) => file['uploaded_by'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    if (uploaderIds.isEmpty) {
      return;
    }

    final response = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', uploaderIds);

    final byId = <String, Map<String, dynamic>>{
      for (final profile in (response as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    for (final file in files) {
      final uploaderId = file['uploaded_by'] as String?;

      if (uploaderId != null) {
        file['uploader'] = byId[uploaderId];
      }
    }
  }

  /// Opens the system file picker (loading full bytes up front, so the
  /// same code path works on both Android and Web — no dart:io branch
  /// needed) and, if the user picked something, uploads it and records
  /// it against [projectId].
  static Future<void> pickAndUploadFile(String projectId) async {
    final result = await FilePicker.platform.pickFiles(withData: true);

    final picked = result?.files.firstOrNull;

    if (picked == null || picked.bytes == null) {
      return;
    }

    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException('Utilisateur non authentifié.');
    }

    final safeName = picked.name.replaceAll(
      RegExp(r'[^\w.\-]'),
      '_',
    );

    final storagePath =
        '$projectId/${DateTime.now().millisecondsSinceEpoch}_$safeName';

    await _client.storage
        .from(_bucket)
        .uploadBinary(storagePath, picked.bytes!);

    await _client.from('project_files').insert({
      'project_id': projectId,
      'storage_path': storagePath,
      'file_name': picked.name,
      'mime_type': _guessMimeType(picked.extension),
      'file_size_bytes': picked.size,
      'uploaded_by': user.id,
    });

    await ActivityService.log(
      projectId: projectId,
      actionType: 'file_uploaded',
      description: 'a ajouté le fichier « ${picked.name} »',
    );
  }

  static String? _guessMimeType(String? extension) {
    switch (extension?.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'mp4':
        return 'video/mp4';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument'
            '.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument'
            '.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument'
            '.presentationml.presentation';
      case 'csv':
        return 'text/csv';
      case 'txt':
        return 'text/plain';
      case 'zip':
        return 'application/zip';
      default:
        return null;
    }
  }

  /// A time-limited link to the actual file bytes. Generated fresh on
  /// every call rather than stored, since the bucket is private and a
  /// stored link would eventually expire silently.
  static Future<String> getDownloadUrl(String storagePath) async {
    final response = await _client.storage
        .from(_bucket)
        .createSignedUrl(storagePath, 300);

    return response;
  }

  static Future<void> deleteFile({
    required String fileId,
    required String storagePath,
  }) async {
    await _client.storage.from(_bucket).remove([storagePath]);

    await _client.from('project_files').delete().eq('id', fileId);
  }
}

extension _FirstOrNull<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
