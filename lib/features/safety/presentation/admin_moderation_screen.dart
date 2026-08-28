import 'package:flutter/material.dart';

import '../data/safety_service.dart';

class AdminModerationScreen extends StatefulWidget {
  const AdminModerationScreen({super.key});

  @override
  State<AdminModerationScreen> createState() => _AdminModerationScreenState();
}

class _AdminModerationScreenState extends State<AdminModerationScreen> {
  String _filter = 'all';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _reports = [];

  static const _filters = <String, String>{
    'all': 'Tous',
    'pending': 'En attente',
    'reviewing': 'En revue',
    'resolved': 'Résolus',
    'dismissed': 'Rejetés',
  };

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
      final reports = await SafetyService.getAdminReports(status: _filter);
      if (!mounted) return;
      setState(() => _reports = reports);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Accès administrateur requis ou erreur de chargement.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setFilter(String value) async {
    setState(() => _filter = value);
    await _load();
  }

  Future<void> _action(Map<String, dynamic> report, String action) async {
    final controller = TextEditingController();
    final labels = {
      'review': 'Prendre en revue',
      'warning': 'Avertir l’utilisateur',
      'hide': 'Masquer le contenu',
      'remove': 'Retirer le contenu',
      'dismiss': 'Rejeter le signalement',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(labels[action] ?? 'Action'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 5000,
          decoration: const InputDecoration(
            labelText: 'Note de modération',
            hintText: 'Explique la décision pour l’historique interne…',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    final note = controller.text;
    controller.dispose();
    if (confirmed != true) return;

    try {
      await SafetyService.moderateReport(reportId: '${report['id']}', action: action, note: note);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${labels[action]} effectué.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action refusée : $e')));
    }
  }

  String _target(Map<String, dynamic> r) {
    if (r['reported_profile_id'] != null) return 'Profil';
    if (r['reported_project_id'] != null) return 'Projet';
    if (r['reported_comment_id'] != null) return 'Commentaire';
    return 'Message';
  }

  Color _statusColor(BuildContext context, String status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      'pending' => scheme.primary,
      'reviewing' => scheme.tertiary,
      'resolved' => scheme.primary,
      'dismissed' => scheme.outline,
      _ => scheme.outline,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Modération'),
        actions: [
          IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _filter == entry.key,
                    onSelected: (_) => _setFilter(entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    if (_reports.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: const [SizedBox(height: 180), Center(child: Text('Aucun signalement dans cette vue.'))]),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _reports.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final r = _reports[index];
          final status = '${r['status']}';
          final color = _statusColor(context, status);
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${r['reason']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                  Chip(label: Text(_filters[status] ?? status), side: BorderSide(color: color.withValues(alpha: .35))),
                ]),
                const SizedBox(height: 6),
                Text('${_target(r)} • ${r['created_at']}'),
                if ('${r['description']}'.trim().isNotEmpty && r['description'] != null) ...[
                  const SizedBox(height: 10),
                  Text('${r['description']}'),
                ],
                if (r['resolution_note'] != null && '${r['resolution_note']}'.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Note : ${r['resolution_note']}', style: Theme.of(context).textTheme.bodySmall),
                ],
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (status != 'reviewing' && status != 'resolved' && status != 'dismissed') OutlinedButton.icon(onPressed: () => _action(r, 'review'), icon: const Icon(Icons.visibility_outlined), label: const Text('Revoir')),
                  if (status != 'resolved' && status != 'dismissed') ...[
                    FilledButton.tonalIcon(onPressed: () => _action(r, 'warning'), icon: const Icon(Icons.warning_amber_rounded), label: const Text('Avertir')),
                    OutlinedButton.icon(onPressed: () => _action(r, 'hide'), icon: const Icon(Icons.visibility_off_outlined), label: const Text('Masquer')),
                    OutlinedButton.icon(onPressed: () => _action(r, 'remove'), icon: const Icon(Icons.delete_outline), label: const Text('Retirer')),
                    TextButton(onPressed: () => _action(r, 'dismiss'), child: const Text('Rejeter')),
                  ],
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}
