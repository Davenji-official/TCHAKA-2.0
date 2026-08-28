import 'package:flutter/material.dart';

import '../data/reputation_service.dart';

class ProjectReviewsScreen extends StatefulWidget {
  const ProjectReviewsScreen({
    super.key,
    required this.projectId,
    required this.projectTitle,
  });

  final String projectId;
  final String projectTitle;

  @override
  State<ProjectReviewsScreen> createState() => _ProjectReviewsScreenState();
}

class _ProjectReviewsScreenState extends State<ProjectReviewsScreen> {
  List<Map<String, dynamic>> _targets = [];
  bool _loading = true;
  String? _error;
  final Set<String> _saving = {};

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
      final targets = await ReputationService.getReviewTargets(widget.projectId);
      if (!mounted) return;
      setState(() {
        _targets = targets;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les évaluations.';
      });
    }
  }

  Future<void> _review(Map<String, dynamic> target) async {
    final revieweeId = target['profile_id']?.toString();
    if (revieweeId == null || revieweeId.isEmpty || _saving.contains(revieweeId)) {
      return;
    }

    final result = await showModalBottomSheet<_ReviewDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReviewSheet(
        name: _memberName(target),
        initialRating: (target['my_rating'] as num?)?.toInt() ?? 0,
        initialComment: target['my_comment']?.toString() ?? '',
      ),
    );

    if (result == null || !mounted) return;

    setState(() => _saving.add(revieweeId));
    try {
      await ReputationService.submitReview(
        projectId: widget.projectId,
        revieweeId: revieweeId,
        rating: result.rating,
        comment: result.comment,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Évaluation enregistrée.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Évaluation impossible : $e')),
      );
    } finally {
      if (mounted) setState(() => _saving.remove(revieweeId));
    }
  }

  String _memberName(Map<String, dynamic> member) {
    final fullName = member['full_name']?.toString().trim();
    final username = member['username']?.toString().trim();
    if (fullName != null && fullName.isNotEmpty) return fullName;
    if (username != null && username.isNotEmpty) return '@$username';
    return 'Membre TCHAKA';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Évaluer la collaboration')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.star_outline_rounded, size: 56),
          const SizedBox(height: 16),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 18),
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

    if (_targets.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.verified_rounded, size: 56),
          const SizedBox(height: 16),
          Text(
            'Toutes les évaluations sont terminées.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Les évaluations sont liées aux collaborations réelles et terminées.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.projectTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Une réputation fiable se construit à partir de collaborations réelles. '
                  'Évalue les personnes avec qui tu as travaillé.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ..._targets.map(_buildTarget),
      ],
    );
  }

  Widget _buildTarget(Map<String, dynamic> target) {
    final id = target['profile_id']?.toString() ?? '';
    final reviewed = target['my_rating'] != null;
    final saving = _saving.contains(id);
    final avatar = target['avatar_url']?.toString();
    final name = _memberName(target);
    final rating = (target['my_rating'] as num?)?.toInt() ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundImage:
                  avatar != null && avatar.isNotEmpty ? NetworkImage(avatar) : null,
              child: avatar == null || avatar.isEmpty
                  ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?')
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  if ((target['role']?.toString() ?? '').isNotEmpty)
                    Text(target['role'].toString()),
                  if (reviewed) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: List.generate(
                        5,
                        (index) => Icon(
                          index < rating ? Icons.star_rounded : Icons.star_border_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: saving ? null : () => _review(target),
              child: Text(reviewed ? 'Modifier' : 'Évaluer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewDraft {
  const _ReviewDraft({
    required this.rating,
    required this.comment,
  });

  final int rating;
  final String comment;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({
    required this.name,
    required this.initialRating,
    required this.initialComment,
  });

  final String name;
  final int initialRating;
  final String initialComment;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = widget.initialRating.clamp(0, 5);
  late final TextEditingController _comment =
      TextEditingController(text: widget.initialComment);

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Évaluer ${widget.name}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  5,
                  (index) => IconButton(
                    tooltip: '${index + 1} étoile${index == 0 ? '' : 's'}',
                    onPressed: () => setState(() => _rating = index + 1),
                    iconSize: 38,
                    icon: Icon(
                      index < _rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLength: 2000,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Commentaire (facultatif)',
                hintText: 'Décris brièvement la collaboration.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _rating == 0
                    ? null
                    : () => Navigator.of(context).pop(
                          _ReviewDraft(
                            rating: _rating,
                            comment: _comment.text.trim(),
                          ),
                        ),
                child: const Text('Enregistrer l’évaluation'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
