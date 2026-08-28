import 'package:flutter/material.dart';

import '../data/safety_service.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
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
      final reports = await SafetyService.getMyReports();
      if (!mounted) return;
      setState(() => _reports = reports);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Impossible de charger tes signalements.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(String status) => switch (status) {
    'pending' => 'En attente',
    'reviewing' => 'En revue',
    'resolved' => 'Traité',
    'dismissed' => 'Rejeté',
    _ => status,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mes signalements')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _reports.isEmpty
                      ? ListView(children: const [SizedBox(height: 180), Center(child: Text('Tu n’as envoyé aucun signalement.'))])
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _reports.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final r = _reports[index];
                            return Card(
                              child: ListTile(
                                leading: const Icon(Icons.flag_outlined),
                                title: Text('${r['reason']}'),
                                subtitle: Text('${r['created_at']}'),
                                trailing: Chip(label: Text(_statusLabel('${r['status']}'))),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
