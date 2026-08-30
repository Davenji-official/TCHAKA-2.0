import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../theme/app_theme.dart';
import '../../../core/media/video_controller_factory.dart';
import '../data/status_service.dart';

class CreateStatusScreen extends StatefulWidget {
  const CreateStatusScreen({super.key, this.projectId, this.isShort = false});

  /// When set, the status is posted inside that project's workspace
  /// instead of the personal/global stories bar.
  final String? projectId;
  final bool isShort;

  @override
  State<CreateStatusScreen> createState() => _CreateStatusScreenState();
}

class _CreateStatusScreenState extends State<CreateStatusScreen> {
  final _captionController = TextEditingController();

  XFile? _media;
  String? _mediaType;
  Uint8List? _mediaBytes;
  VideoPlayerController? _videoController;

  bool _posting = false;

  @override
  void dispose() {
    _captionController.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _pick(String mediaType, ImageSource source) async {
    final picker = ImagePicker();

    XFile? picked;

    try {
      picked = mediaType == 'video'
          ? await picker.pickVideo(
              source: source,
              maxDuration: const Duration(seconds: 60),
            )
          : await picker.pickImage(
              source: source,
              maxWidth: 1600,
              imageQuality: 88,
            );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible d’accéder à l’appareil photo ou à la galerie.',
          ),
        ),
      );

      return;
    }

    if (picked == null || !mounted) {
      return;
    }

    final bytes = await picked.readAsBytes();
    _videoController?.dispose();
    _videoController = null;

    if (mediaType == 'video') {
      final controller = await createVideoController(picked);

      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();

      _videoController = controller;
    }

    setState(() {
      _media = picked;
      _mediaType = mediaType;
      _mediaBytes = bytes;
    });
  }

  Future<void> _showSourcePicker(String mediaType) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre avec la caméra'),
              onTap: () {
                Navigator.pop(context);
                _pick(mediaType, ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir depuis l’appareil'),
              onTap: () {
                Navigator.pop(context);
                _pick(mediaType, ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _post() async {
    final media = _media;
    final mediaType = _mediaType;

    if (media == null || mediaType == null || _posting) {
      return;
    }

    setState(() {
      _posting = true;
    });

    try {
      await StatusService.createStatus(
        media: media,
        mediaType: mediaType,
        caption: _captionController.text,
        projectId: widget.projectId,
        isShort: widget.isShort,
      );

      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _posting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de publier ce statut.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(widget.isShort ? 'Nouveau Short' : 'Nouveau statut'),
        actions: [
          if (_media != null)
            TextButton(
              onPressed: _posting ? null : _post,
              child: Text(
                _posting ? 'Publication...' : 'Publier',
                style: const TextStyle(
                  color: TchakaTheme.tchakaYellow,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _media == null ? _buildPicker() : _buildPreview(),
      ),
    );
  }

  Widget _buildPicker() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.auto_stories_outlined,
              color: TchakaTheme.tchakaYellow,
              size: 56,
            ),
            const SizedBox(height: 18),
            Text(
              widget.isShort
                  ? 'Un Short est une vidéo verticale publique et permanente.'
                  : 'Ton statut disparaît après 24h.',
              style: TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            if (!widget.isShort) ...[
              FilledButton.icon(
                onPressed: () => _showSourcePicker('image'),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Photo'),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: () => _showSourcePicker('video'),
              icon: const Icon(Icons.videocam_outlined),
              label: Text(widget.isShort ? 'Filmer ou choisir une vidéo' : 'Vidéo'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: _mediaType == 'video' && _videoController != null
                ? AspectRatio(
                    aspectRatio: _videoController!.value.aspectRatio,
                    child: VideoPlayer(_videoController!),
                  )
                : Image.memory(_mediaBytes!, fit: BoxFit.contain),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: TextField(
            controller: _captionController,
            style: const TextStyle(color: Colors.white),
            maxLength: 500,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'Ajouter une légende...',
              hintStyle: const TextStyle(color: Colors.white54),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.08),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
