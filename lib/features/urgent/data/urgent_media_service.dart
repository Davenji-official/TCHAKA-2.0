import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class UrgentMediaService {
  UrgentMediaService._();

  static final SupabaseClient _client = Supabase.instance.client;
  static const String _bucket = 'urgent-media';

  static Future<Map<String, dynamic>> uploadAndCreate({
    required String urgencyId,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    int? width,
    int? height,
    double? durationSeconds,
    int sortOrder = 0,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Utilisateur non connecté.');

    _validateMedia(bytes.length, mimeType);

    final safe = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = _extension(mimeType, safe);
    final base = safe.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final path = '${user.id}/$urgencyId/${DateTime.now().microsecondsSinceEpoch}_${base.isEmpty ? 'media' : base}.$ext';

    await _client.storage.from(_bucket).uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mimeType, upsert: false),
    );

    try {
      final row = await _client.from('urgent_media').insert({
      'urgency_id': urgencyId,
      'uploaded_by': user.id,
      'storage_path': path,
      'media_type': mimeType.startsWith('video/') ? 'video' : 'image',
      'mime_type': mimeType,
      'file_size_bytes': bytes.length,
      'width': width,
      'height': height,
      'duration_seconds': durationSeconds,
      'sort_order': sortOrder,
      }).select().single();
      return Map<String, dynamic>.from(row);
    } catch (error) {
      try {
        await _client.storage.from(_bucket).remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  static Future<List<Map<String, dynamic>>> getUrgencyMedia(String urgencyId) async {
    final response = await _client.from('urgent_media').select().eq('urgency_id', urgencyId).order('sort_order').order('created_at', ascending: false);
    return (response as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static String getPublicUrl(String storagePath) => _client.storage.from(_bucket).getPublicUrl(storagePath);

  static Future<void> deleteMedia(Map<String, dynamic> media) async {
    final path = media['storage_path']?.toString();
    final id = media['id']?.toString();
    if (path != null && path.isNotEmpty) await _client.storage.from(_bucket).remove([path]);
    if (id != null && id.isNotEmpty) await _client.from('urgent_media').delete().eq('id', id);
  }

  static void _validateMedia(int sizeBytes, String mimeType) {
    const maxBytes = 100 * 1024 * 1024;
    const allowed = {
      'image/jpeg',
      'image/png',
      'image/webp',
      'video/mp4',
      'video/quicktime',
    };
    if (!allowed.contains(mimeType)) {
      throw ArgumentError('Type de média non pris en charge: $mimeType');
    }
    if (sizeBytes <= 0 || sizeBytes > maxBytes) {
      throw ArgumentError('La taille du média doit être comprise entre 1 octet et 100 Mo.');
    }
  }

  static String _extension(String mimeType, String name) {
    final existing = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(name)?.group(1);
    if (existing != null) return existing.toLowerCase();
    if (mimeType == 'video/mp4') return 'mp4';
    if (mimeType == 'video/quicktime') return 'mov';
    if (mimeType == 'image/png') return 'png';
    if (mimeType == 'image/webp') return 'webp';
    return 'jpg';
  }
}
