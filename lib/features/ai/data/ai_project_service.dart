import 'package:supabase_flutter/supabase_flutter.dart';

class AiProjectService {
  AiProjectService._();

  static final SupabaseClient _client = Supabase.instance.client;
  static const String _functionName = 'ai-project-copilot';

  static Future<Map<String, dynamic>> getUsage() async {
    final response = await _client.functions.invoke(
      _functionName,
      body: const {'action': 'usage'},
    );

    final data = _asMap(response.data);
    return _asMap(data['usage']);
  }

  static Future<Map<String, dynamic>> structureIdea(
    String idea,
  ) async {
    final clean = idea.trim();

    if (clean.length < 20) {
      throw const FormatException(
        'Décris ton idée avec au moins 20 caractères.',
      );
    }

    final response = await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'structure',
        'idea': clean,
      },
    );

    final data = _asMap(response.data);
    if (data['error'] != null) {
      throw StateError(data['error'].toString());
    }

    return _asMap(data['project']);
  }

  static Future<String> createProject({
    required Map<String, dynamic> draft,
    String? country,
    String? city,
  }) async {
    final response = await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'create',
        'draft': draft,
        'country': country?.trim() ?? '',
        'city': city?.trim() ?? '',
      },
    );

    final data = _asMap(response.data);
    if (data['error'] != null) {
      throw StateError(data['error'].toString());
    }

    final projectId = data['project_id']?.toString().trim() ?? '';
    if (projectId.isEmpty) {
      throw StateError('Le projet a été créé sans identifiant.');
    }

    return projectId;
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }
}
