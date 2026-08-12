import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../data/status_service.dart';
import 'create_status_screen.dart';
import 'status_viewer_screen.dart';

/// Horizontal strip of story circles at the top of the feed — your own
/// (with a + to add), then everyone you follow who has an active
/// status, unseen ones ringed in yellow.
class StatusBar extends StatefulWidget {
  const StatusBar({super.key, this.projectId});

  /// When set, shows that project's workspace statuses instead of the
  /// personal/global stories bar, and new statuses are posted scoped
  /// to that project.
  final String? projectId;

  @override
  State<StatusBar> createState() => _StatusBarState();
}

class _StatusBarState extends State<StatusBar> {
  List<List<Map<String, dynamic>>> _groups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final statuses = await StatusService.getFeedStatuses();

      final byAuthor = <String, List<Map<String, dynamic>>>{};

      for (final status in statuses) {
        final authorId = status['author_id'] as String;
        byAuthor.putIfAbsent(authorId, () => []).add(status);
      }

      final me = StatusService.currentUserId;

      final groups = byAuthor.values.toList()
        ..sort((a, b) {
          final aMine = a.first['author_id'] == me;
          final bMine = b.first['author_id'] == me;

          if (aMine != bMine) return aMine ? -1 : 1;

          final aUnseen = a.any((s) => s['viewed_by_me'] != true);
          final bUnseen = b.any((s) => s['viewed_by_me'] != true);

          if (aUnseen != bUnseen) return aUnseen ? -1 : 1;

          return 0;
        });

      for (final group in groups) {
        group.sort(
          (a, b) => (a['created_at'] as String).compareTo(
            b['created_at'] as String,
          ),
        );
      }

      if (!mounted) return;

      setState(() {
        _groups = groups;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _openViewer(int index) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          groups: _groups,
          startGroupIndex: index,
        ),
      ),
    );

    _load();
  }

  Future<void> _createStatus() async {
    final posted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateStatusScreen()),
    );

    if (posted == true) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(height: 96);
    }

    final me = StatusService.currentUserId;
    final myGroupIndex = _groups.indexWhere(
      (group) => group.first['author_id'] == me,
    );

    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          _StoryCircle(
            label: 'Toi',
            avatarUrl: myGroupIndex >= 0
                ? (_groups[myGroupIndex].first['author']?['avatar_url']
                      as String?)
                : null,
            hasStatus: myGroupIndex >= 0,
            allSeen: false,
            showAddBadge: true,
            onTap: myGroupIndex >= 0
                ? () => _openViewer(myGroupIndex)
                : _createStatus,
            onLongPress: myGroupIndex >= 0 ? _createStatus : null,
          ),
          for (var i = 0; i < _groups.length; i++)
            if (_groups[i].first['author_id'] != me)
              Builder(
                builder: (context) {
                  final author =
                      _groups[i].first['author'] as Map<String, dynamic>?;
                  final name =
                      (author?['full_name'] as String?)?.trim().isNotEmpty ==
                          true
                      ? author!['full_name'] as String
                      : (author?['username'] as String? ?? 'TCHAKA');
                  final allSeen = _groups[i].every(
                    (s) => s['viewed_by_me'] == true,
                  );

                  return _StoryCircle(
                    label: name,
                    avatarUrl: author?['avatar_url'] as String?,
                    hasStatus: true,
                    allSeen: allSeen,
                    onTap: () => _openViewer(i),
                  );
                },
              ),
        ],
      ),
    );
  }
}

class _StoryCircle extends StatelessWidget {
  const _StoryCircle({
    required this.label,
    required this.avatarUrl,
    required this.hasStatus,
    required this.allSeen,
    required this.onTap,
    this.showAddBadge = false,
    this.onLongPress,
  });

  final String label;
  final String? avatarUrl;
  final bool hasStatus;
  final bool allSeen;
  final bool showAddBadge;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: hasStatus && !allSeen
                    ? const LinearGradient(
                        colors: [
                          TchakaTheme.tchakaYellow,
                          Color(0xFFFF8A3D),
                        ],
                      )
                    : null,
                border: !hasStatus || allSeen
                    ? Border.all(
                        color: TchakaTheme.textMuted.withValues(alpha: 0.4),
                        width: 1.5,
                      )
                    : null,
              ),
              child: Stack(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black,
                    ),
                    padding: const EdgeInsets.all(2),
                    child: CircleAvatar(
                      radius: 27,
                      backgroundImage: avatarUrl?.trim().isNotEmpty == true
                          ? NetworkImage(avatarUrl!)
                          : null,
                      child: avatarUrl?.trim().isNotEmpty != true
                          ? const Icon(Icons.person_outline)
                          : null,
                    ),
                  ),
                  if (showAddBadge)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: TchakaTheme.tchakaYellow,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black, width: 2),
                        ),
                        child: const Icon(
                          Icons.add,
                          size: 13,
                          color: Colors.black,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 64,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
