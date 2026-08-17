import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../theme/app_theme.dart';
import '../../messaging/data/messaging_service.dart';
import '../../messaging/presentation/chat_screen.dart';
import '../data/urgent_service.dart';
import '../domain/urgent_need.dart';

class UrgentDetailScreen extends StatefulWidget {
  const UrgentDetailScreen({super.key, required this.urgencyId});

  final String urgencyId;

  @override
  State<UrgentDetailScreen> createState() => _UrgentDetailScreenState();
}

class _UrgentDetailScreenState extends State<UrgentDetailScreen> {
  UrgentNeed? _need;
  bool _loading = true;
  bool _actionLoading = false;
  bool _changed = false;

  bool get _isAuthor =>
      _need?.authorId != null &&
      _need!.authorId == Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
    });

    final need = await UrgentService.getUrgency(widget.urgencyId);

    if (!mounted) return;

    setState(() {
      _need = need;
      _loading = false;
    });
  }

  Future<void> _mobilize() async {
    if (_need == null || _actionLoading) return;

    setState(() => _actionLoading = true);

    try {
      await UrgentService.startMobilization(_need!.id);
      _changed = true;
      await _load();
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  Future<void> _resolve() async {
    if (_need == null || _actionLoading) return;

    setState(() => _actionLoading = true);

    try {
      await UrgentService.resolveUrgency(_need!.id);
      _changed = true;
      await _load();
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  Future<void> _messageAuthor() async {
    final authorId = _need?.authorId;
    if (authorId == null) return;

    try {
      final conversationId =
          await MessagingService.getOrCreateDirectConversation(authorId);

      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: 'À propos de : ${_need!.title}',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de contacter l’auteur.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Urgence')),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : _need == null
            ? const Center(child: Text('Introuvable.'))
            : _buildContent(_need!),
      ),
    );
  }

  Widget _buildContent(UrgentNeed need) {
    final color = switch (need.severity) {
      UrgentSeverity.critical => TchakaTheme.danger,
      UrgentSeverity.high => TchakaTheme.warning,
      UrgentSeverity.medium => TchakaTheme.info,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            switch (need.severity) {
              UrgentSeverity.critical => 'Critique',
              UrgentSeverity.high => 'Élevée',
              UrgentSeverity.medium => 'Modérée',
            },
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          need.title,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(need.description),
        if (need.location?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 18),
              const SizedBox(width: 6),
              Text(need.location!),
            ],
          ),
        ],
        if (need.category.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.label_outline_rounded, size: 18),
              const SizedBox(width: 6),
              Text(need.category),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              need.status == UrgentStatus.mobilizing
                  ? Icons.groups_rounded
                  : Icons.radio_button_checked_rounded,
              size: 18,
              color: need.status == UrgentStatus.mobilizing
                  ? TchakaTheme.success
                  : color,
            ),
            const SizedBox(width: 6),
            Text(
              need.status == UrgentStatus.mobilizing
                  ? 'Mobilisation en cours'
                  : 'Active',
            ),
          ],
        ),
        const SizedBox(height: 28),
        if (_isAuthor) ...[
          if (need.status != UrgentStatus.mobilizing)
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _actionLoading ? null : _mobilize,
                icon: const Icon(Icons.groups_outlined),
                label: const Text('Marquer "Mobilisation en cours"'),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: _actionLoading ? null : _resolve,
              style: FilledButton.styleFrom(
                backgroundColor: TchakaTheme.success,
              ),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Marquer comme résolu'),
            ),
          ),
        ] else
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: _messageAuthor,
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Contacter — je peux aider'),
            ),
          ),
      ],
    );
  }
}
