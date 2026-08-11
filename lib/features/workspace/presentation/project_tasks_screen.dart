import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../collaboration/data/collaboration_service.dart';
import '../data/task_service.dart';

const _statuses = ['todo', 'in_progress', 'in_review', 'done'];

const _statusLabels = {
  'todo': 'À faire',
  'in_progress': 'En cours',
  'in_review': 'En révision',
  'done': 'Terminé',
};

const _priorityLabels = {
  'low': 'Faible',
  'normal': 'Normale',
  'high': 'Élevée',
  'urgent': 'Urgente',
};

const _priorityColors = {
  'low': TchakaTheme.textMuted,
  'normal': TchakaTheme.info,
  'high': TchakaTheme.warning,
  'urgent': TchakaTheme.danger,
};

class ProjectTasksScreen extends StatefulWidget {
  const ProjectTasksScreen({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectTasksScreen> createState() => _ProjectTasksScreenState();
}

class _ProjectTasksScreenState extends State<ProjectTasksScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final Stream<List<Map<String, dynamic>>> _tasksStream;

  List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _statuses.length, vsync: this);
    _tasksStream = TaskService.streamTasks(widget.projectId);
    _loadMembers();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await CollaborationService.getMembers(
        widget.projectId,
      );

      if (!mounted) return;

      setState(() {
        _members = members;
      });
    } catch (_) {
      // Best-effort: the assignee picker just stays empty.
    }
  }

  Future<void> _openTaskForm({Map<String, dynamic>? task}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _TaskFormSheet(
        projectId: widget.projectId,
        members: _members,
        task: task,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tâches'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: _statuses
              .map((status) => Tab(text: _statusLabels[status]))
              .toList(),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openTaskForm(),
        child: const Icon(Icons.add_task_rounded),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _tasksStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Impossible de charger les tâches.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            );
          }

          final allTasks = snapshot.data ?? const [];

          return TabBarView(
            controller: _tabController,
            children: _statuses.map((status) {
              final tasks = allTasks
                  .where((task) => task['status'] == status)
                  .toList();

              return _TaskColumn(
                tasks: tasks,
                onTap: (task) => _openTaskForm(task: task),
                onMove: (task, newStatus) =>
                    TaskService.updateStatus(task['id'] as String, newStatus),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

class _TaskColumn extends StatelessWidget {
  const _TaskColumn({
    required this.tasks,
    required this.onTap,
    required this.onMove,
  });

  final List<Map<String, dynamic>> tasks;
  final ValueChanged<Map<String, dynamic>> onTap;
  final void Function(Map<String, dynamic> task, String newStatus) onMove;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.checklist_rounded, size: 48),
          const SizedBox(height: 14),
          Text(
            'Rien ici pour l’instant.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final task = tasks[index];

        return _TaskCard(
          task: task,
          onTap: () => onTap(task),
          onMove: (newStatus) => onMove(task, newStatus),
        );
      },
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onTap,
    required this.onMove,
  });

  final Map<String, dynamic> task;
  final VoidCallback onTap;
  final ValueChanged<String> onMove;

  @override
  Widget build(BuildContext context) {
    final priority = task['priority'] as String? ?? 'normal';
    final assignee = task['assignee'] as Map<String, dynamic>?;
    final dueDate = task['due_date'] as String?;
    final status = task['status'] as String? ?? 'todo';

    return Material(
      color: Theme.of(context).cardTheme.color,
      borderRadius: BorderRadius.circular(TchakaTheme.radiusMedium),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TchakaTheme.radiusMedium),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task['title'] as String? ?? '',
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    onSelected: onMove,
                    itemBuilder: (context) => _statuses
                        .where((s) => s != status)
                        .map(
                          (s) => PopupMenuItem<String>(
                            value: s,
                            child: Text('Déplacer vers ${_statusLabels[s]}'),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
              if ((task['description'] as String?)?.trim().isNotEmpty ==
                  true) ...[
                const SizedBox(height: 4),
                Text(
                  task['description'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: TchakaTheme.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (_priorityColors[priority] ?? TchakaTheme.info)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _priorityLabels[priority] ?? priority,
                      style: TextStyle(
                        color: _priorityColors[priority],
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (dueDate != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.event_outlined,
                      size: 13,
                      color: TchakaTheme.textMuted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      dueDate,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: TchakaTheme.textMuted),
                    ),
                  ],
                  const Spacer(),
                  if (assignee != null)
                    CircleAvatar(
                      radius: 12,
                      backgroundImage:
                          (assignee['avatar_url'] as String?)
                                  ?.trim()
                                  .isNotEmpty ==
                              true
                          ? NetworkImage(assignee['avatar_url'] as String)
                          : null,
                      child:
                          (assignee['avatar_url'] as String?)
                                  ?.trim()
                                  .isNotEmpty !=
                              true
                          ? const Icon(Icons.person_outline, size: 12)
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskFormSheet extends StatefulWidget {
  const _TaskFormSheet({
    required this.projectId,
    required this.members,
    this.task,
  });

  final String projectId;
  final List<Map<String, dynamic>> members;
  final Map<String, dynamic>? task;

  @override
  State<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<_TaskFormSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  late String _priority;
  String? _assigneeId;
  DateTime? _dueDate;

  bool _saving = false;

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();

    _titleController = TextEditingController(
      text: widget.task?['title'] as String? ?? '',
    );
    _descriptionController = TextEditingController(
      text: widget.task?['description'] as String? ?? '',
    );
    _priority = widget.task?['priority'] as String? ?? 'normal';
    _assigneeId = widget.task?['assignee_id'] as String?;

    final dueDateRaw = widget.task?['due_date'] as String?;
    _dueDate = dueDateRaw != null ? DateTime.tryParse(dueDateRaw) : null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );

    if (picked != null) {
      setState(() {
        _dueDate = picked;
      });
    }
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty || _saving) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      if (_isEditing) {
        await TaskService.updateTask(
          taskId: widget.task!['id'] as String,
          title: _titleController.text,
          description: _descriptionController.text,
          priority: _priority,
          assigneeId: _assigneeId,
          clearAssignee: _assigneeId == null,
          dueDate: _dueDate,
          clearDueDate: _dueDate == null,
        );
      } else {
        await TaskService.createTask(
          projectId: widget.projectId,
          title: _titleController.text,
          description: _descriptionController.text,
          priority: _priority,
          assigneeId: _assigneeId,
          dueDate: _dueDate,
        );
      }

      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’enregistrer la tâche.')),
      );
    }
  }

  Future<void> _delete() async {
    if (!_isEditing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette tâche ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await TaskService.deleteTask(widget.task!['id'] as String);

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(TchakaTheme.radiusLarge),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: TchakaTheme.textMuted,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Text(
                _isEditing ? 'Modifier la tâche' : 'Nouvelle tâche',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Titre',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _descriptionController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description (optionnel)',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Priorité',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _priorityLabels.entries.map((entry) {
                  final selected = _priority == entry.key;

                  return ChoiceChip(
                    label: Text(entry.value),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _priority = entry.key;
                      });
                    },
                  );
                }).toList(),
              ),
              if (widget.members.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Assigné à',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: _assigneeId,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      child: Text('Personne'),
                    ),
                    ...widget.members.map((member) {
                      final name =
                          (member['full_name'] as String?)
                                  ?.trim()
                                  .isNotEmpty ==
                              true
                          ? member['full_name'] as String
                          : (member['username'] as String? ?? 'Membre');

                      return DropdownMenuItem<String?>(
                        value: member['profile_id'] as String?,
                        child: Text(name),
                      );
                    }),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _assigneeId = value;
                    });
                  },
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _dueDate == null
                          ? 'Aucune échéance'
                          : 'Échéance : ${_dueDate!.day.toString().padLeft(2, '0')}/'
                                '${_dueDate!.month.toString().padLeft(2, '0')}/'
                                '${_dueDate!.year}',
                    ),
                  ),
                  TextButton(
                    onPressed: _pickDueDate,
                    child: const Text('Choisir'),
                  ),
                  if (_dueDate != null)
                    IconButton(
                      tooltip: 'Retirer',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _dueDate = null),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  if (_isEditing) ...[
                    IconButton(
                      onPressed: _delete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: TchakaTheme.danger,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                        _saving ? 'Enregistrement...' : 'Enregistrer',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
