import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../messaging/data/messaging_service.dart';
import '../../messaging/presentation/chat_screen.dart';
import '../data/matching_service.dart';

class ProjectMatchesScreen extends StatefulWidget {
  const ProjectMatchesScreen({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectMatchesScreen> createState() => _ProjectMatchesScreenState();
}

class _ProjectMatchesScreenState extends State<ProjectMatchesScreen> {
  final List<Map<String, dynamic>> _matches = [];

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
      final matches = await MatchingService.getProjectMatches(
        widget.projectId,
      );

      if (!mounted) return;

      setState(() {
        _matches
          ..clear()
          ..addAll(matches);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger les recommandations.';
      });
    }
  }

  Future<void> _message(Map<String, dynamic> profile) async {
    try {
      final conversationId =
          await MessagingService.getOrCreateDirectConversation(
            profile['profile_id'] as String,
          );

      if (!mounted) return;

      final name =
          (profile['full_name'] as String?)?.trim().isNotEmpty == true
          ? profile['full_name'] as String
          : (profile['username'] as String? ?? 'Utilisateur');

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: name,
            avatarUrl: profile['avatar_url'] as String?,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de démarrer la conversation.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Talents recommandés')),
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

    if (_matches.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.person_search_outlined, size: 52),
          const SizedBox(height: 16),
          Text(
            'Aucun profil ne correspond encore.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Ajoute les compétences recherchées sur ce projet pour '
            'que TCHAKA puisse te suggérer des profils.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: _matches.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _MatchCard(
          profile: _matches[index],
          onMessage: () => _message(_matches[index]),
        );
      },
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.profile, required this.onMessage});

  final Map<String, dynamic> profile;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = profile['avatar_url'] as String?;
    final fullName = profile['full_name'] as String?;
    final username = profile['username'] as String?;
    final isVerified = profile['is_verified'] == true;
    final matchingSkills =
        (profile['matching_skills'] as num?)?.toInt() ?? 0;
    final requiredSkills =
        (profile['required_skills'] as num?)?.toInt() ?? 0;
    final matchedRequired =
        (profile['matched_required_skills'] as num?)?.toInt() ?? 0;
    final averageRating =
        (profile['average_rating'] as num?)?.toDouble();
    final locationMatch = profile['location_match'] == true;

    final displayName = fullName?.trim().isNotEmpty == true
        ? fullName!
        : (username ?? 'Utilisateur TCHAKA');

    return Material(
      color: Theme.of(context).cardTheme.color,
      borderRadius: BorderRadius.circular(TchakaTheme.radiusLarge),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundImage: avatarUrl?.trim().isNotEmpty == true
                      ? NetworkImage(avatarUrl!)
                      : null,
                  child: avatarUrl?.trim().isNotEmpty != true
                      ? const Icon(Icons.person_outline)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (isVerified) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: TchakaTheme.info,
                            ),
                          ],
                        ],
                      ),
                      if (averageRating != null)
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: TchakaTheme.tchakaYellow,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              averageRating.toStringAsFixed(1),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: onMessage,
                  child: const Text('Message'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (matchingSkills > 0)
                  _MatchChip(
                    label: '$matchingSkills compétence'
                        '${matchingSkills > 1 ? 's' : ''} en commun',
                    color: TchakaTheme.tchakaYellow,
                  ),
                if (requiredSkills > 0)
                  _MatchChip(
                    label:
                        '$matchedRequired/$requiredSkills requises',
                    color: matchedRequired == requiredSkills
                        ? TchakaTheme.success
                        : TchakaTheme.warning,
                  ),
                if (locationMatch)
                  const _MatchChip(
                    label: 'Même pays',
                    color: TchakaTheme.info,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MatchChip extends StatelessWidget {
  const _MatchChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
