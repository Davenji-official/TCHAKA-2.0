import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../profile/data/profile_service.dart';
import '../data/ai_project_service.dart';

class AiProjectCopilotScreen extends StatefulWidget {
  const AiProjectCopilotScreen({super.key});

  @override
  State<AiProjectCopilotScreen> createState() =>
      _AiProjectCopilotScreenState();
}

class _AiProjectCopilotScreenState
    extends State<AiProjectCopilotScreen> {
  final _ideaController = TextEditingController();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _problemController = TextEditingController();
  final _solutionController = TextEditingController();
  final _businessModelController = TextEditingController();

  Map<String, dynamic>? _draft;
  Map<String, dynamic>? _usage;
  String? _country;
  String? _city;
  String? _error;
  bool _loading = false;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  @override
  void dispose() {
    _ideaController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _problemController.dispose();
    _solutionController.dispose();
    _businessModelController.dispose();
    super.dispose();
  }

  Future<void> _loadContext() async {
    try {
      final results = await Future.wait<dynamic>([
        AiProjectService.getUsage(),
        ProfileService.getCurrentProfile(),
      ]);

      if (!mounted) return;

      final usage = results[0] as Map<String, dynamic>;
      final profile = results[1] as Map<String, dynamic>?;

      setState(() {
        _usage = usage;
        _country = profile?['country']?.toString();
        _city = profile?['city']?.toString();
      });
    } catch (_) {
      // The copilot remains usable if the optional usage/profile
      // context cannot be loaded.
    }
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();

    final idea = _ideaController.text.trim();
    if (idea.length < 20) {
      setState(() {
        _error =
            'Décris ton idée avec au moins 20 caractères pour que TCHAKA AI puisse la structurer.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final draft = await AiProjectService.structureIdea(idea);
      _applyDraft(draft);

      final usage = await AiProjectService.getUsage();

      if (!mounted) return;
      setState(() {
        _draft = draft;
        _usage = usage;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = _friendlyError(error);
      });
    }
  }

  void _applyDraft(Map<String, dynamic> draft) {
    _titleController.text = _string(draft['title']);
    _descriptionController.text = _string(draft['description']);
    _problemController.text = _string(draft['problem_statement']);
    _solutionController.text = _string(draft['solution_description']);
    _businessModelController.text = _string(draft['business_model']);
  }

  Future<void> _createProject() async {
    final original = _draft;
    if (original == null) return;

    setState(() {
      _creating = true;
      _error = null;
    });

    final draft = Map<String, dynamic>.from(original);
    draft['title'] = _titleController.text.trim();
    draft['description'] = _descriptionController.text.trim();
    draft['problem_statement'] = _problemController.text.trim();
    draft['solution_description'] = _solutionController.text.trim();
    draft['business_model'] = _businessModelController.text.trim();

    try {
      final projectId = await AiProjectService.createProject(
        draft: draft,
        country: _country,
        city: _city,
      );

      if (!mounted) return;

      setState(() {
        _creating = false;
      });

      context.go('/projects/$projectId');
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _creating = false;
        _error = _friendlyError(error);
      });
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');

    if (message.contains('429') ||
        message.toLowerCase().contains('limite mensuelle')) {
      return 'Tu as atteint ta limite mensuelle de générations IA.';
    }

    if (message.toLowerCase().contains('session')) {
      return 'Ta session a expiré. Reconnecte-toi puis réessaie.';
    }

    return message.isEmpty
        ? 'Impossible de terminer cette opération.'
        : message;
  }

  String _string(dynamic value) => value?.toString().trim() ?? '';

  List<String> _strings(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasDraft = _draft != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'TCHAKA AI',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
          children: [
            _hero(theme),
            const SizedBox(height: 18),
            _usageCard(),
            const SizedBox(height: 18),
            _ideaCard(),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _errorCard(),
            ],
            if (hasDraft) ...[
              const SizedBox(height: 22),
              _draftEditor(),
              const SizedBox(height: 16),
              _listSection(
                'Utilisateurs cibles',
                Icons.people_alt_outlined,
                _strings(_draft!['target_users']),
              ),
              _listSection(
                'Objectifs',
                Icons.flag_outlined,
                _strings(_draft!['objectives']),
              ),
              _listSection(
                'Fonctionnalités',
                Icons.auto_awesome_outlined,
                _strings(_draft!['features']),
              ),
              _listSection(
                'Compétences nécessaires',
                Icons.handyman_outlined,
                _strings(_draft!['required_skills']),
              ),
              _listSection(
                'Rôles à rechercher',
                Icons.groups_outlined,
                _strings(_draft!['team_roles']),
              ),
              _listSection(
                'Risques',
                Icons.warning_amber_outlined,
                _strings(_draft!['risks']),
              ),
              _listSection(
                'Prochaines étapes',
                Icons.route_outlined,
                _strings(_draft!['next_steps']),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 58,
                child: FilledButton.icon(
                  onPressed: _creating ? null : _createProject,
                  icon: _creating
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.rocket_launch_rounded),
                  label: Text(
                    _creating
                        ? 'Création du projet...'
                        : 'Créer le projet TCHAKA',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Le projet sera créé comme brouillon. Tu pourras ensuite le compléter et le publier.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hero(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(26),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            color: Color(0xFFFFD54A),
            size: 42,
          ),
          SizedBox(height: 14),
          Text(
            'De ton idée à ton projet.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'TCHAKA AI structure ton idée en problème, solution, objectifs, fonctionnalités et équipe à constituer.',
            style: TextStyle(
              color: Colors.white70,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _usageCard() {
    final used = _usage?['used'];
    final remaining = _usage?['remaining'];
    final limit = _usage?['limit_value'];

    if (used == null || remaining == null || limit == null) {
      return const SizedBox.shrink();
    }

    return Card(
      child: ListTile(
        leading: const Icon(Icons.bolt_rounded),
        title: const Text(
          'Générations IA',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('$remaining sur $limit restantes ce mois-ci'),
        trailing: Text(
          '$used/$limit',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  Widget _ideaCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Quelle est ton idée ?',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Explique librement le problème que tu veux résoudre et pour qui.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _ideaController,
              minLines: 6,
              maxLines: 10,
              maxLength: 6000,
              enabled: !_loading && !_creating,
              decoration: InputDecoration(
                hintText:
                    'Ex. Je veux aider les petits commerçants à vendre leurs produits en ligne...',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                onPressed: _loading || _creating ? null : _generate,
                icon: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded),
                label: Text(
                  _loading
                      ? 'TCHAKA AI réfléchit...'
                      : 'Structurer mon idée',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _draftEditor() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Projet proposé',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            _editor(
              _titleController,
              'Nom du projet',
              Icons.title_rounded,
            ),
            _editor(
              _descriptionController,
              'Description',
              Icons.description_outlined,
              minLines: 4,
            ),
            _editor(
              _problemController,
              'Problème',
              Icons.report_problem_outlined,
              minLines: 4,
            ),
            _editor(
              _solutionController,
              'Solution',
              Icons.lightbulb_outline_rounded,
              minLines: 4,
            ),
            _editor(
              _businessModelController,
              'Modèle économique',
              Icons.payments_outlined,
              minLines: 3,
            ),
          ],
        ),
      ),
    );
  }

  Widget _editor(
    TextEditingController controller,
    String label,
    IconData icon, {
    int minLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        minLines: minLines,
        maxLines: minLines == 1 ? 2 : 7,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _listSection(
    String title,
    IconData icon,
    List<String> values,
  ) {
    if (values.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...values.map(
              (value) => Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: Text(value)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard() {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
