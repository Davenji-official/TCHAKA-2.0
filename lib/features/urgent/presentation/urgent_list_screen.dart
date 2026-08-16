import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../data/urgent_service.dart';
import '../domain/urgent_need.dart';
import 'create_urgent_screen.dart';
import 'urgent_detail_screen.dart';

const _severityColors = {
  UrgentSeverity.critical: TchakaTheme.danger,
  UrgentSeverity.high: TchakaTheme.warning,
  UrgentSeverity.medium: TchakaTheme.info,
};

const _severityLabels = {
  UrgentSeverity.critical: 'Critique',
  UrgentSeverity.high: 'Élevée',
  UrgentSeverity.medium: 'Modérée',
};

class UrgentListScreen extends StatefulWidget {
  const UrgentListScreen({super.key});

  @override
  State<UrgentListScreen> createState() => _UrgentListScreenState();
}

class _UrgentListScreenState extends State<UrgentListScreen> {
  final List<UrgentNeed> _needs = [];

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
      await UrgentService.expireOldUrgencies();
    } catch (_) {
      // Non-critical: the list still filters expired items client-side.
    }

    try {
      final needs = await UrgentService.getActiveUrgencies();

      if (!mounted) return;

      setState(() {
        _needs
          ..clear()
          ..addAll(needs);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger les urgences.';
      });
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateUrgentScreen()),
    );

    if (created == true) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Urgences')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: TchakaTheme.danger,
        icon: const Icon(Icons.campaign_outlined, color: Colors.white),
        label: const Text(
          'Lancer une alerte',
          style: TextStyle(color: Colors.white),
        ),
      ),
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

    if (_needs.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.check_circle_outline_rounded, size: 52),
          const SizedBox(height: 16),
          Text(
            'Aucune urgence active pour l’instant.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Une catastrophe, un besoin critique ? Lance une alerte '
            'géolocalisée pour mobiliser experts, proches et '
            'financeurs.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
      itemCount: _needs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final need = _needs[index];
        final color = _severityColors[need.severity] ?? TchakaTheme.info;

        return Material(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(TchakaTheme.radiusLarge),
          child: InkWell(
            borderRadius: BorderRadius.circular(TchakaTheme.radiusLarge),
            onTap: () async {
              final changed = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => UrgentDetailScreen(urgencyId: need.id),
                ),
              );
              if (changed == true) _load();
            },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  TchakaTheme.radiusLarge,
                ),
                border: Border(
                  left: BorderSide(color: color, width: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _severityLabels[need.severity] ?? '',
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (need.status == UrgentStatus.mobilizing) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.groups_rounded,
                          size: 14,
                          color: TchakaTheme.success,
                        ),
                        const SizedBox(width: 2),
                        const Text(
                          'Mobilisation en cours',
                          style: TextStyle(
                            fontSize: 11,
                            color: TchakaTheme.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    need.title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    need.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: TchakaTheme.textSecondary),
                  ),
                  if (need.location?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: TchakaTheme.textMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          need.location!,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: TchakaTheme.textMuted),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
