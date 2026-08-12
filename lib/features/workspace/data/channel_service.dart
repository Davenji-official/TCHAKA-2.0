import 'package:supabase_flutter/supabase_flutter.dart';

class ChannelService {
  ChannelService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> listChannels(
    String projectId,
  ) async {
    final response = await _client.rpc(
      'list_project_channels',
      params: {'p_project_id': projectId},
    );

    return (response as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  /// Finds (or creates, if this is the first member to open it) the
  /// channel identified by [channelKey] within [projectId], returning
  /// its conversation id.
  static Future<String> getOrCreateChannel({
    required String projectId,
    required String channelKey,
    required String title,
  }) async {
    final response = await _client.rpc(
      'get_or_create_project_channel',
      params: {
        'p_project_id': projectId,
        'p_channel_key': channelKey,
        'p_title': title,
      },
    );

    return response as String;
  }

  /// Derives a stable, unique-enough channel_key from a free-form
  /// channel name the user typed (e.g. "Marketing !" -> "marketing").
  static String slugify(String title) {
    final base = title
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    if (base.isEmpty) {
      return 'canal-${DateTime.now().millisecondsSinceEpoch}';
    }

    return base;
  }
}
