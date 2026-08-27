import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/global_search_service.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  Timer? _debounce;
  List<Map<String, dynamic>> _results = const [];
  String _type = 'all';
  bool _loading = false;
  String? _error;
  String _lastQuery = '';

  static const _filters = <String, String>{
    'all': 'Tout',
    'people': 'Personnes',
    'projects': 'Projets',
    'skills': 'Compétences',
    'shorts': 'Shorts',
  };

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();

    if (query.length < 2) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
        _lastQuery = '';
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.length < 2) return;

    setState(() {
      _loading = true;
      _error = null;
      _lastQuery = query;
    });

    try {
      final results = await GlobalSearchService.search(
        query: query,
        type: _type,
      );

      if (!mounted) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible d’effectuer la recherche. Réessaie.';
      });
    }
  }

  Future<void> _setType(String type) async {
    if (_type == type) return;
    setState(() => _type = type);
    if (_controller.text.trim().length >= 2) {
      await _search();
    }
  }

  void _openResult(Map<String, dynamic> result) {
    final kind = result['result_type']?.toString();
    final id = result['id']?.toString();
    if (id == null || id.isEmpty) return;

    switch (kind) {
      case 'person':
        context.push('/profile/$id');
        break;
      case 'project':
        context.push('/projects/$id');
        break;
      case 'short':
        context.push('/shorts/$id');
        break;
      case 'skill':
        final encoded = Uri.encodeComponent(
          result['title']?.toString() ?? '',
        );
        context.push('/search?skill=$encoded');
        break;
    }
  }

  IconData _iconFor(String kind) {
    switch (kind) {
      case 'person':
        return Icons.person_outline_rounded;
      case 'project':
        return Icons.rocket_launch_outlined;
      case 'skill':
        return Icons.psychology_alt_outlined;
      case 'short':
        return Icons.play_circle_outline_rounded;
      default:
        return Icons.search_rounded;
    }
  }

  String _labelFor(String kind) {
    switch (kind) {
      case 'person':
        return 'Personne';
      case 'project':
        return 'Projet';
      case 'skill':
        return 'Compétence';
      case 'short':
        return 'Short';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final queryTooShort =
        _controller.text.trim().isNotEmpty &&
        _controller.text.trim().length < 2;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          onChanged: _onQueryChanged,
          decoration: InputDecoration(
            hintText: 'Personnes, projets, compétences, Shorts...',
            border: InputBorder.none,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Effacer',
                    onPressed: () {
                      _controller.clear();
                      setState(() {
                        _results = const [];
                        _lastQuery = '';
                        _error = null;
                      });
                      _focusNode.requestFocus();
                    },
                    icon: const Icon(Icons.clear_rounded),
                  ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 58,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: _filters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final entry = _filters.entries.elementAt(index);
                  return ChoiceChip(
                    label: Text(entry.value),
                    selected: _type == entry.key,
                    onSelected: (_) => _setType(entry.key),
                  );
                },
              ),
            ),
            if (_loading)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _buildBody(queryTooShort),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool queryTooShort) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 52),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _search,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    if (_controller.text.trim().isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.travel_explore_rounded, size: 64),
              SizedBox(height: 18),
              Text(
                'Découvre l’écosystème TCHAKA',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8),
              Text(
                'Recherche des personnes, des projets, des compétences et des Shorts.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (queryTooShort) {
      return const Center(
        child: Text('Saisis au moins 2 caractères.'),
      );
    }

    if (!_loading && _results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off_rounded, size: 58),
              const SizedBox(height: 16),
              Text(
                'Aucun résultat pour « $_lastQuery »',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Essaie un autre mot-clé ou une autre catégorie.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final result = _results[index];
        final kind = result['result_type']?.toString() ?? '';
        final title = result['title']?.toString().trim();
        final subtitle = result['subtitle']?.toString().trim();
        final imageUrl = result['image_url']?.toString().trim();

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openResult(result),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  _ResultAvatar(
                    imageUrl: imageUrl,
                    icon: _iconFor(kind),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title == null || title.isEmpty
                                    ? 'Sans titre'
                                    : title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _labelFor(kind),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        if (subtitle != null && subtitle.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ResultAvatar extends StatelessWidget {
  const _ResultAvatar({
    required this.imageUrl,
    required this.icon,
  });

  final String? imageUrl;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final validImage =
        imageUrl != null &&
        imageUrl!.isNotEmpty &&
        Uri.tryParse(imageUrl!) != null;

    return CircleAvatar(
      radius: 27,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      backgroundImage: validImage ? NetworkImage(imageUrl!) : null,
      child: validImage ? null : Icon(icon),
    );
  }
}
