import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminModerationScreen extends StatefulWidget {
  const AdminModerationScreen({super.key});

  @override
  State<AdminModerationScreen> createState() => _AdminModerationScreenState();
}

class _AdminModerationScreenState extends State<AdminModerationScreen> {
  final _client = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _reports = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final rows = await _client
          .from('reports')
          .select('id, reporter_id, reported_profile_id, reported_project_id, reported_comment_id, reported_message_id, reason, description, status, reviewed_by, reviewed_at, resolution_note, created_at')
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() { _reports = (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(); });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Accès administrateur requis ou erreur de chargement.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _moderate(Map<String, dynamic> report, String status) async {
    final noteController = TextEditingController();
    final note = await showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(status == 'resolved' ? 'Résoudre le signalement' : status == 'dismissed' ? 'Rejeter le signalement' : 'Passer en revue'),
        content: TextField(
          controller: noteController,
          maxLines: 4,
          maxLength: 5000,
          decoration: const InputDecoration(labelText: 'Note de modération (facultatif)', alignLabelWithHint: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, noteController.text), child: const Text('Confirmer')),
        ],
      ),
    );
    noteController.dispose();
    if (note == null) return;

    try {
      await _client.rpc('moderate_report', params: {
        'p_report_id': report['id'],
        'p_status': status,
        'p_resolution_note': note,
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Action refusée : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Modération'),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _reports.isEmpty
                      ? ListView(children: const [SizedBox(height: 180), Center(child: Text('Aucun signalement.'))])
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _reports.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final r = _reports[index];
                            final status = '${r['status']}';
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(child: Text('${r['reason']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                                    Chip(label: Text(status)),
                                  ]),
                                  const SizedBox(height: 8),
                                  Text('Signalement : ${r['id']}'),
                                  if (r['description'] != null && '${r['description']}'.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text('${r['description']}'),
                                  ],
                                  const SizedBox(height: 12),
                                  Wrap(spacing: 8, runSpacing: 8, children: [
                                    if (status != 'reviewing') OutlinedButton(onPressed: () => _moderate(r, 'reviewing'), child: const Text('Prendre en revue')),
                                    if (status != 'resolved') FilledButton.tonal(onPressed: () => _moderate(r, 'resolved'), child: const Text('Résoudre')),
                                    if (status != 'dismissed') OutlinedButton(onPressed: () => _moderate(r, 'dismissed'), child: const Text('Rejeter')),
                                  ]),
                                ]),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
