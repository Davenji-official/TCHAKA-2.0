import 'package:supabase_flutter/supabase_flutter.dart';

class GlobalSearchService {
  GlobalSearchService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> search({
    required String query,
    String type = 'all',
    int limit = 40,
  }) async {
    final q = query.trim();
    if (q.length < 2) return const [];

    const allowedTypes = {'all', 'people', 'projects', 'skills', 'shorts'};
    final safeType = allowedTypes.contains(type) ? type : 'all';
    final safeLimit = limit.clamp(1, 100);

    final response = await _client.rpc(
      'global_search',
      params: {
        'p_query': q,
        'p_type': safeType,
        'p_limit': safeLimit,
      },
    );

    return (response as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }
}
