import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../theme/app_theme.dart';
import '../../../core/media/video_controller_factory.dart';
import '../../profile/data/skill_service.dart';
import '../data/urgent_service.dart';
import '../data/urgent_media_service.dart';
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
  XFile? _media;
  String? _mediaType;
  Uint8List? _mediaBytes;
  VideoPlayerController? _videoController;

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
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _pickMedia(String mediaType, ImageSource source) async {
    final picker = ImagePicker();
    try {
      final picked = mediaType == 'video'
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 5))
          : await picker.pickImage(source: source, maxWidth: 2200, imageQuality: 88);
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      _videoController?.dispose();
      _videoController = null;
      if (mediaType == 'video') {
        final controller = await createVideoController(picked);
        await controller.initialize();
        await controller.setLooping(true);
        _videoController = controller;
      }
      setState(() { _media = picked; _mediaType = mediaType; _mediaBytes = bytes; });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’accéder à la caméra ou à la galerie.')));
    }
  }

  Future<void> _chooseMedia(String mediaType) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(child: Wrap(children: [
        ListTile(leading: Icon(mediaType == 'image' ? Icons.photo_camera_outlined : Icons.videocam_outlined), title: Text(mediaType == 'image' ? 'Prendre une photo' : 'Filmer une vidéo'), onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(leading: Icon(mediaType == 'image' ? Icons.photo_library_outlined : Icons.video_library_outlined), title: Text(mediaType == 'image' ? 'Choisir une photo' : 'Choisir une vidéo'), onTap: () => Navigator.pop(context, ImageSource.gallery)),
      ])),
    );
    if (source != null) await _pickMedia(mediaType, source);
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
      final urgency = await UrgentService.createUrgency(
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

      final media = _media;
      final mediaType = _mediaType;
      if (media != null && mediaType != null) {
        final bytes = await media.readAsBytes();
        await UrgentMediaService.uploadAndCreate(
          urgencyId: urgency.id,
          bytes: bytes,
          fileName: media.name,
          mimeType: media.mimeType ?? (mediaType == 'video' ? 'video/mp4' : 'image/jpeg'),
          sortOrder: 0,
        );
      }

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
            Text('Preuves et contexte (optionnel)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            const Text('Ajoute une photo ou une vidéo depuis ton appareil, ou filme directement la situation.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: _saving ? null : () => _chooseMedia('image'), icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Photo'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: _saving ? null : () => _chooseMedia('video'), icon: const Icon(Icons.videocam_outlined), label: const Text('Vidéo'))),
            ]),
            if (_media != null) ...[
              const SizedBox(height: 10),
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: Colors.black12), child: Row(children: [
                Icon(_mediaType == 'video' ? Icons.video_file_outlined : Icons.image_outlined), const SizedBox(width: 10), Expanded(child: Text(_media!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                IconButton(onPressed: _saving ? null : () => setState(() { _media = null; _mediaType = null; _videoController?.dispose(); _videoController = null; }), icon: const Icon(Icons.close)),
              ])),
            ],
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
