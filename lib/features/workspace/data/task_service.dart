import 'package:supabase_flutter/supabase_flutter.dart';

class TaskService {
  TaskService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  /// Live Kanban board for a project: every (non-realtime-filtered) task,
  /// each with its assignee's public profile attached under `assignee`.
  static Stream<List<Map<String, dynamic>>> streamTasks(
    String projectId,
  ) {
    return _client
        .from('project_tasks')
        .stream(primaryKey: ['id'])
        .eq('project_id', projectId)
        .order('created_at')
        .asyncMap(_attachAssignees);
  }

  static Future<List<Map<String, dynamic>>> _attachAssignees(
    List<Map<String, dynamic>> tasks,
  ) async {
    final rows = tasks.map(Map<String, dynamic>.from).toList();

    final assigneeIds = rows
        .map((task) => task['assignee_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();

    if (assigneeIds.isEmpty) {
      return rows;
    }

    final response = await _client
        .from('public_profiles')
        .select('id, username, full_name, avatar_url')
        .inFilter('id', assigneeIds);

    final profilesById = <String, Map<String, dynamic>>{
      for (final profile in (response as List<dynamic>))
        (profile as Map)['id'] as String: Map<String, dynamic>.from(
          profile,
        ),
    };

    for (final task in rows) {
      final assigneeId = task['assignee_id'] as String?;

      if (assigneeId != null) {
        task['assignee'] = profilesById[assigneeId];
      }
    }

    return rows;
  }

  static Future<void> createTask({
    required String projectId,
    required String title,
    String? description,
    String priority = 'normal',
    String? assigneeId,
    DateTime? dueDate,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw const AuthException('Utilisateur non authentifié.');
    }

    final trimmedTitle = title.trim();

    if (trimmedTitle.isEmpty) {
      return;
    }

    await _client.from('project_tasks').insert({
      'project_id': projectId,
      'title': trimmedTitle,
      if (description?.trim().isNotEmpty == true)
        'description': description!.trim(),
      'priority': priority,
      if (assigneeId != null) 'assignee_id': assigneeId,
      if (dueDate != null)
        'due_date': dueDate.toIso8601String().split('T').first,
      'created_by': user.id,
    });
  }

  static Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    String? status,
    String? priority,
    String? assigneeId,
    bool clearAssignee = false,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) async {
    final updates = <String, dynamic>{};

    if (title != null && title.trim().isNotEmpty) {
      updates['title'] = title.trim();
    }

    if (description != null) {
      updates['description'] = description.trim().isEmpty
          ? null
          : description.trim();
    }

    if (status != null) {
      updates['status'] = status;
    }

    if (priority != null) {
      updates['priority'] = priority;
    }

    if (clearAssignee) {
      updates['assignee_id'] = null;
    } else if (assigneeId != null) {
      updates['assignee_id'] = assigneeId;
    }

    if (clearDueDate) {
      updates['due_date'] = null;
    } else if (dueDate != null) {
      updates['due_date'] = dueDate.toIso8601String().split('T').first;
    }

    if (updates.isEmpty) {
      return;
    }

    await _client.from('project_tasks').update(updates).eq('id', taskId);
  }

  static Future<void> updateStatus(String taskId, String status) async {
    await _client
        .from('project_tasks')
        .update({'status': status})
        .eq('id', taskId);
  }

  static Future<void> deleteTask(String taskId) async {
    await _client.from('project_tasks').delete().eq('id', taskId);
  }
}
