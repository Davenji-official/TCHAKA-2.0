import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../profile/data/skill_service.dart';
import '../data/urgent_service.dart';
import '../domain/urgent_need.dart';

class CreateUrgentScreen extends StatefulWidget {
  const CreateUrgentScreen({super.key});

  @override
  State<CreateUrgentScreen> createState() => _CreateUrgentScreenState();
}

class _CreateUrgentScreenState extends State<CreateUrgentScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  final _locationController = TextEditingController();

  UrgentSeverity _severity = UrgentSeverity.high;
  final Set<UrgentTargetType> _targets = {UrgentTargetType.nearby};

  List<Map<String, dynamic>> _allSkills = [];
  final Set<String> _requiredSkillIds = {};

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSkills();
  }

  Future<void> _loadSkills() async {
    try {
      final skills = await SkillService.getAllSkills();

      if (mounted) {
        setState(() {
          _allSkills = skills;
        });
      }
    } catch (_) {
      // La création reste possible même sans la liste de compétences.
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_titleController.text.trim().isEmpty ||
        _descriptionController.text.trim().isEmpty ||
        _saving) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Titre et description sont obligatoires.'),
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await UrgentService.createUrgency(
        title: _titleController.text,
        description: _descriptionController.text,
        category: _categoryController.text,
        severity: _severity,
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text,
        targetTypes: _targets.toList(),
        requiredSkillIds: _requiredSkillIds.toList(),
      );

      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de publier l’alerte.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lancer une alerte')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TchakaTheme.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(
                  TchakaTheme.radiusMedium,
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: TchakaTheme.danger),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Réservé aux besoins réellement urgents — ça va '
                      'être poussé en priorité aux personnes concernées.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Titre *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descriptionController,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Description *',
                hintText: 'Que se passe-t-il, de quoi avez-vous besoin ?',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _categoryController,
              decoration: const InputDecoration(
                labelText: 'Catégorie',
                hintText: 'Ex. inondation, santé, logistique...',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _locationController,
              decoration: const InputDecoration(
                labelText: 'Lieu',
                hintText: 'Ville, quartier...',
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Gravité',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: UrgentSeverity.values.map((severity) {
                return ChoiceChip(
                  label: Text(_severityText(severity)),
                  selected: _severity == severity,
                  onSelected: (_) => setState(() => _severity = severity),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text(
              'Qui doit être alerté en priorité ?',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: UrgentTargetType.values.map((target) {
                return FilterChip(
                  label: Text(_targetText(target)),
                  selected: _targets.contains(target),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _targets.add(target);
                      } else {
                        _targets.remove(target);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            if (_allSkills.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'Compétences recherchées (optionnel)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              const Text(
                'Les personnes qui ont ces compétences seront '
                'notifiées en priorité.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _allSkills.map((skill) {
                  final id = skill['id'] as String;
                  final name = skill['name'] as String? ?? '';

                  return FilterChip(
                    label: Text(name),
                    selected: _requiredSkillIds.contains(id),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _requiredSkillIds.add(id);
                        } else {
                          _requiredSkillIds.remove(id);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: TchakaTheme.danger,
                ),
                icon: const Icon(Icons.campaign_outlined),
                label: Text(_saving ? 'Publication...' : 'Publier l’alerte'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _severityText(UrgentSeverity severity) {
    switch (severity) {
      case UrgentSeverity.critical:
        return 'Critique';
      case UrgentSeverity.high:
        return 'Élevée';
      case UrgentSeverity.medium:
        return 'Modérée';
    }
  }

  String _targetText(UrgentTargetType target) {
    switch (target) {
      case UrgentTargetType.expert:
        return 'Experts du domaine';
      case UrgentTargetType.organization:
        return 'Organisations';
      case UrgentTargetType.nearby:
        return 'Personnes à proximité';
      case UrgentTargetType.investor:
        return 'Investisseurs/financeurs';
      case UrgentTargetType.follower:
        return 'Mes abonnés';
    }
  }
}
