import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/presentation/profile_screen.dart';

class ShortDetailScreen extends StatefulWidget {
  const ShortDetailScreen({super.key, required this.shortId});

  final String shortId;

  @override
  State<ShortDetailScreen> createState() => _ShortDetailScreenState();
}

class _ShortDetailScreenState extends State<ShortDetailScreen> {
  Map<String, dynamic>? _short;
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await Supabase.instance.client
          .from('statuses')
          .select(
            'id, author_id, media_url, media_type, caption, created_at, is_short',
          )
          .eq('id', widget.shortId)
          .eq('is_short', true)
          .maybeSingle();

      if (row == null) {
        throw Exception('Short introuvable.');
      }

      final data = Map<String, dynamic>.from(row);
      final mediaUrl = data['media_url']?.toString() ?? '';
      if (mediaUrl.isEmpty || data['media_type']?.toString() != 'video') {
        throw Exception('Ce Short ne peut pas être lu.');
      }

      final controller = VideoPlayerController.networkUrl(Uri.parse(mediaUrl));
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();

      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _short = data;
        _controller = controller;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger ce Short.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final short = _short;
    final controller = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Short'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : short == null || controller == null
                  ? const SizedBox.shrink()
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: AspectRatio(
                            aspectRatio: controller.value.aspectRatio,
                            child: VideoPlayer(controller),
                          ),
                        ),
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 28,
                          child: _buildOverlay(short),
                        ),
                      ],
                    ),
    );
  }

  Widget _buildOverlay(Map<String, dynamic> short) {
    final authorId = short['author_id']?.toString();
    final caption = short['caption']?.toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (authorId != null && authorId.isNotEmpty)
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PublicProfileScreen(userId: authorId),
              ),
            ),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.person_outline),
            label: const Text('Voir le créateur'),
          ),
        if (caption != null && caption.isNotEmpty)
          Text(
            caption,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              shadows: [
                Shadow(blurRadius: 8, color: Colors.black),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.video_library_outlined,
              color: Colors.white70,
              size: 56,
            ),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                _load();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }
}
