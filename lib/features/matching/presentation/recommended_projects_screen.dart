import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/app_theme.dart';
import '../data/matching_service.dart';

class RecommendedProjectsScreen extends StatefulWidget {
  const RecommendedProjectsScreen({super.key});

  @override
  State<RecommendedProjectsScreen> createState() =>
      _RecommendedProjectsScreenState();
}

class _RecommendedProjectsScreenState
    extends State<RecommendedProjectsScreen> {
  final List<Map<String, dynamic>> _projects = [];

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
      final projects = await MatchingService.getRecommendedProjects();

      if (!mounted) return;

      setState(() {
        _projects
          ..clear()
          ..addAll(projects);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger tes recommandations.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Opportunités pour toi')),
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

    if (_projects.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.travel_explore_rounded, size: 52),
          const SizedBox(height: 16),
          Text(
            'Rien de pertinent pour l’instant.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Ajoute des compétences à ton profil pour voir '
            'apparaître les projets qui te correspondent.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: _projects.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _RecommendedProjectCard(project: _projects[index]);
      },
    );
  }
}

class _RecommendedProjectCard extends StatelessWidget {
  const _RecommendedProjectCard({required this.project});

  final Map<String, dynamic> project;

  /// Une phrase honnête, pas un pourcentage inventé — le score brut
  /// que renvoie recommend_projects n'est pas borné à 100, l'afficher
  /// comme "92 % compatible" serait trompeur. On explique plutôt les
  /// raisons concrètes, dans l'ordre de poids réel du calcul.
  String _whyRecommended({
    required int matchingSkills,
    required int requiredMatching,
    required bool sameCountry,
  }) {
    final reasons = <String>[];

    if (requiredMatching > 0) {
      reasons.add('tu as des compétences activement recherchées');
    } else if (matchingSkills > 0) {
      reasons.add('tes compétences correspondent à ce projet');
    }

    if (sameCountry) {
      reasons.add('vous êtes dans le même pays');
    }

    if (reasons.isEmpty) {
      return 'Recommandé pour toi';
    }

    return 'Recommandé car ${reasons.join(' et ')}';
  }

  @override
  Widget build(BuildContext context) {
    final matchingSkills =
        (project['matching_skills'] as num?)?.toInt() ?? 0;
    final requiredMatching =
        (project['required_matching_skills'] as num?)?.toInt() ?? 0;
    final locationScore =
        (project['location_score'] as num?)?.toDouble() ?? 0;
    final sameCountry = locationScore > 0;
    final title = project['title'] as String? ?? 'Projet';
    final category = project['category'] as String?;
    final coverUrl = project['cover_image_url'] as String?;
    final city = project['city'] as String?;
    final country = project['country'] as String?;

    final location = [
      city,
      country,
    ].where((part) => part?.trim().isNotEmpty == true).join(', ');

    return Material(
      color: Theme.of(context).cardTheme.color,
      borderRadius: BorderRadius.circular(TchakaTheme.radiusLarge),
      child: InkWell(
        borderRadius: BorderRadius.circular(TchakaTheme.radiusLarge),
        onTap: () => context.push('/projects/${project['project_id']}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(
                  TchakaTheme.radiusMedium,
                ),
                child: Container(
                  width: 64,
                  height: 64,
                  color: TchakaTheme.surfaceHighest,
                  child: coverUrl?.trim().isNotEmpty == true
                      ? Image.network(
                          coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.image_not_supported_outlined,
                          ),
                        )
                      : const Icon(Icons.rocket_launch_outlined),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (category?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 2),
                      Text(
                        category!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: TchakaTheme.textSecondary),
                      ),
                    ],
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        location,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: TchakaTheme.textMuted),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (matchingSkills > 0 || sameCountry)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          _whyRecommended(
                            matchingSkills: matchingSkills,
                            requiredMatching: requiredMatching,
                            sameCountry: sameCountry,
                          ),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: TchakaTheme.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                        ),
                      ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (matchingSkills > 0)
                          _MatchChip(
                            label: '$matchingSkills compétence'
                                '${matchingSkills > 1 ? 's' : ''} '
                                'en commun',
                            color: TchakaTheme.tchakaYellow,
                          ),
                        if (requiredMatching > 0)
                          _MatchChip(
                            label: '$requiredMatching requise'
                                '${requiredMatching > 1 ? 's' : ''} ✓',
                            color: TchakaTheme.success,
                          ),
                        if (sameCountry)
                          const _MatchChip(
                            label: 'Même pays',
                            color: TchakaTheme.info,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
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
