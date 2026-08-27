import 'package:flutter/material.dart';

import '../data/safety_service.dart';

class ReportDialog extends StatefulWidget {
  const ReportDialog({
    super.key,
    this.profileId,
    this.projectId,
    this.commentId,
    this.messageId,
  });

  final String? profileId;
  final String? projectId;
  final String? commentId;
  final String? messageId;

  static Future<bool?> show(
    BuildContext context, {
    String? profileId,
    String? projectId,
    String? commentId,
    String? messageId,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ReportDialog(
        profileId: profileId,
        projectId: projectId,
        commentId: commentId,
        messageId: messageId,
      ),
    );
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  final _description = TextEditingController();
  String _reason = 'spam';
  bool _loading = false;

  static const _reasons = <String, String>{
    'spam': 'Spam',
    'harassment': 'Harcèlement',
    'fraud': 'Fraude',
    'scam': 'Arnaque',
    'hate': 'Haine',
    'sexual_content': 'Contenu sexuel',
    'violence': 'Violence',
    'copyright': 'Droits d’auteur',
    'impersonation': 'Usurpation d’identité',
    'misinformation': 'Désinformation',
    'other': 'Autre',
  };

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      await SafetyService.report(
        profileId: widget.profileId,
        projectId: widget.projectId,
        commentId: widget.commentId,
        messageId: widget.messageId,
        reason: _reason,
        description: _description.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Signalement envoyé. Merci.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible d’envoyer le signalement : $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Signaler', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Choisis la raison la plus proche de ce que tu as constaté.'),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                initialValue: _reason,
                decoration: const InputDecoration(labelText: 'Motif'),
                items: _reasons.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
                onChanged: _loading ? null : (value) => setState(() => _reason = value ?? _reason),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _description,
                maxLines: 5,
                maxLength: 5000,
                decoration: const InputDecoration(
                  labelText: 'Détails (facultatif)',
                  hintText: 'Explique ce qui pose problème…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _loading ? null : _submit,
                icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.flag_outlined),
                label: Text(_loading ? 'Envoi…' : 'Envoyer le signalement'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
