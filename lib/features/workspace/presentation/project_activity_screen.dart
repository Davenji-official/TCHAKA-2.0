import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../data/activity_service.dart';

const _actionIcons = {
  'task_created': Icons.add_task_rounded,
  'task_moved': Icons.swap_horiz_rounded,
  'file_uploaded': Icons.upload_file_rounded,
};

class ProjectActivityScreen extends StatefulWidget {
  const ProjectActivityScreen({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectActivityScreen> createState() => _ProjectActivityScreenState();
}

class _ProjectActivityScreenState extends State<ProjectActivityScreen> {
  final List<Map<String, dynamic>> _entries = [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await ActivityService.getActivity(widget.projectId);

      if (!mounted) return;

      setState(() {
        _entries
          ..clear()
          ..addAll(entries);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger l’activité.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Activité')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 20),
          Center(
            child: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
          ),
        ],
      );
    }

    if (_entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.history_rounded, size: 52),
          const SizedBox(height: 16),
          Text(
            'Rien à afficher pour l’instant.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Les actions de l’équipe (tâches, fichiers...) '
            'apparaîtront ici au fil du temps.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      itemCount: _entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final entry = _entries[index];
        final actor = entry['actor'] as Map<String, dynamic>?;
        final actorName =
            (actor?['full_name'] as String?)?.trim().isNotEmpty == true
            ? actor!['full_name'] as String
            : (actor?['username'] as String? ?? 'Quelqu’un');

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: TchakaTheme.tchakaYellow.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _actionIcons[entry['action_type']] ??
                      Icons.circle_outlined,
                  size: 15,
                  color: TchakaTheme.tchakaYellow,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: actorName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextSpan(
                            text: ' ${entry['description']}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _relativeTime(
                        DateTime.parse(entry['created_at'] as String),
                      ),
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: TchakaTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _relativeTime(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);

    if (diff.inMinutes < 1) return 'à l’instant';
    if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'il y a ${diff.inDays} j';

    return '${dateTime.day.toString().padLeft(2, '0')}/'
        '${dateTime.month.toString().padLeft(2, '0')}';
  }
}
