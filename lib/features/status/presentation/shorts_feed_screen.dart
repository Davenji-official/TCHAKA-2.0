import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/status_service.dart';
import 'status_viewer_screen.dart' show CommentsSheet;
import 'create_status_screen.dart';

/// A genuinely public, permanent, TikTok-style vertical feed — distinct
/// from the 24h stories bar. Every short is just a status with
/// is_short = true (migration 067), so likes/comments/reposts already
/// built for statuses work here unchanged.
class ShortsFeedScreen extends StatefulWidget {
  const ShortsFeedScreen({super.key});

  @override
  State<ShortsFeedScreen> createState() => _ShortsFeedScreenState();
}

class _ShortsFeedScreenState extends State<ShortsFeedScreen> {
  final PageController _pageController = PageController();
  final List<Map<String, dynamic>> _shorts = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _currentIndex = 0;

  static const _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
    });

    try {
      final shorts = await StatusService.getShorts(limit: _pageSize);

      if (!mounted) return;

      setState(() {
        _shorts
          ..clear()
          ..addAll(shorts);
        _hasMore = shorts.length >= _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() => _loadingMore = true);

    try {
      final more = await StatusService.getShorts(
        limit: _pageSize,
        offset: _shorts.length,
      );

      if (!mounted) return;

      setState(() {
        _shorts.addAll(more);
        _hasMore = more.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        title: const Text('Shorts'),
        actions: [
          IconButton(
            tooltip: 'Créer un Short',
            onPressed: () async {
              final posted = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const CreateStatusScreen(isShort: true)),
              );
              if (posted == true) _load();
            },
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.white54),
            )
          : _shorts.isEmpty
          ? const Center(
              child: Text(
                'Aucun short pour l’instant.',
                style: TextStyle(color: Colors.white70),
              ),
            )
          : PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.vertical,
              itemCount: _shorts.length,
              onPageChanged: (index) {
                setState(() => _currentIndex = index);

                if (index >= _shorts.length - 3) {
                  _loadMore();
                }
              },
              itemBuilder: (context, index) {
                return _ShortPage(
                  short: _shorts[index],
                  isActive: index == _currentIndex,
                  onLikeChanged: (liked, count) {
                    setState(() {
                      _shorts[index]['liked_by_me'] = liked;
                      _shorts[index]['like_count'] = count;
                    });
                  },
                );
              },
            ),
    );
  }
}

class _ShortPage extends StatefulWidget {
  const _ShortPage({
    required this.short,
    required this.isActive,
    required this.onLikeChanged,
  });

  final Map<String, dynamic> short;
  final bool isActive;
  final void Function(bool liked, int count) onLikeChanged;

  @override
  State<_ShortPage> createState() => _ShortPageState();
}

class _ShortPageState extends State<_ShortPage> {
  VideoPlayerController? _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();

    if (widget.short['media_type'] == 'video') {
      _initVideo();
    }
  }

  @override
  void didUpdateWidget(covariant _ShortPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (_controller == null) return;

    if (widget.isActive && !oldWidget.isActive) {
      _controller!.play();
    } else if (!widget.isActive && oldWidget.isActive) {
      _controller!.pause();
    }
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.short['media_url'] as String),
    );

    try {
      await controller.initialize();
      controller.setLooping(true);

      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _initialized = true;
      });

      if (widget.isActive) {
        controller.play();
      }
    } catch (_) {
      // Pas de vidéo lisible : on affiche juste le reste de l'overlay.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggleLike() async {
    final liked = await StatusService.toggleLike(widget.short['id'] as String);
    final currentCount = (widget.short['like_count'] as num?)?.toInt() ?? 0;

    widget.onLikeChanged(
      liked,
      liked ? currentCount + 1 : (currentCount - 1).clamp(0, 1 << 31),
    );
  }

  void _openComments() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black87,
      builder: (context) => CommentsSheet(
        statusId: widget.short['id'] as String,
      ),
    );
  }

  Future<void> _repost() async {
    try {
      await StatusService.repostStatus(widget.short);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Partagé dans ton statut.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de partager.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final short = widget.short;
    final author = short['author'] as Map<String, dynamic>?;
    final name = (author?['full_name'] as String?)?.trim().isNotEmpty == true
        ? author!['full_name'] as String
        : (author?['username'] as String? ?? 'Utilisateur');
    final likeCount = (short['like_count'] as num?)?.toInt() ?? 0;
    final likedByMe = short['liked_by_me'] == true;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_initialized && _controller != null)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: _controller!.value.size.width,
              height: _controller!.value.size.height,
              child: VideoPlayer(_controller!),
            ),
          )
        else if (short['media_type'] != 'video')
          Image.network(
            short['media_url'] as String,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          )
        else
          const Center(
            child: CircularProgressIndicator(color: Colors.white54),
          ),

        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black45, Colors.transparent, Colors.black87],
              stops: [0.0, 0.4, 1.0],
            ),
          ),
        ),

        Positioned(
          left: 16,
          right: 90,
          bottom: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundImage:
                        (author?['avatar_url'] as String?)
                                ?.trim()
                                .isNotEmpty ==
                            true
                        ? NetworkImage(author!['avatar_url'] as String)
                        : null,
                    child:
                        (author?['avatar_url'] as String?)
                                ?.trim()
                                .isNotEmpty !=
                            true
                        ? const Icon(Icons.person, size: 16)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if ((short['caption'] as String?)?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(
                  short['caption'] as String,
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ],
          ),
        ),

        Positioned(
          right: 12,
          bottom: 24,
          child: Column(
            children: [
              IconButton(
                onPressed: _toggleLike,
                icon: Icon(
                  likedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: likedByMe ? Colors.redAccent : Colors.white,
                  size: 30,
                ),
              ),
              Text('$likeCount', style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 14),
              IconButton(
                onPressed: _openComments,
                icon: const Icon(
                  Icons.mode_comment_outlined,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              IconButton(
                onPressed: _repost,
                icon: const Icon(
                  Icons.repeat_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
