import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../messaging/data/messaging_service.dart';
import '../data/status_service.dart';

/// Full-screen viewer for one author's stack of statuses. [groups] is the
/// full set of author groups (so swiping past the last status moves on
/// to the next author, Instagram-style); [startGroupIndex] picks where
/// to open.
class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.groups,
    required this.startGroupIndex,
  });

  final List<List<Map<String, dynamic>>> groups;
  final int startGroupIndex;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  late int _groupIndex;
  int _statusIndex = 0;

  late final AnimationController _progressController;
  VideoPlayerController? _videoController;

  static const _imageDuration = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _groupIndex = widget.startGroupIndex;

    _progressController = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _next();
        }
      });

    _loadCurrent();
  }

  @override
  void dispose() {
    _progressController.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _currentGroup =>
      widget.groups[_groupIndex];

  Map<String, dynamic> get _currentStatus =>
      _currentGroup[_statusIndex];

  Future<void> _loadCurrent() async {
    _videoController?.dispose();
    _videoController = null;
    _progressController.stop();
    _progressController.reset();

    final status = _currentStatus;

    StatusService.markViewed(status['id'] as String);

    if (status['media_type'] == 'video') {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(status['media_url'] as String),
      );

      try {
        await controller.initialize();
      } catch (_) {
        // Fall through: still show progress on a fixed timer below.
      }

      if (!mounted) return;

      _videoController = controller;
      controller.play();

      final duration = controller.value.duration;

      _progressController.duration = duration > Duration.zero
          ? duration
          : _imageDuration;
    } else {
      _progressController.duration = _imageDuration;
    }

    if (mounted) {
      setState(() {});
      _progressController.forward(from: 0);
    }
  }

  void _next() {
    if (_statusIndex < _currentGroup.length - 1) {
      setState(() {
        _statusIndex++;
      });
      _loadCurrent();
      return;
    }

    if (_groupIndex < widget.groups.length - 1) {
      setState(() {
        _groupIndex++;
        _statusIndex = 0;
      });
      _loadCurrent();
      return;
    }

    Navigator.of(context).pop();
  }

  void _previous() {
    if (_statusIndex > 0) {
      setState(() {
        _statusIndex--;
      });
      _loadCurrent();
      return;
    }

    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _statusIndex = widget.groups[_groupIndex].length - 1;
      });
      _loadCurrent();
      return;
    }

    _loadCurrent();
  }

  Future<void> _toggleLike() async {
    final status = _currentStatus;
    final liked = await StatusService.toggleLike(status['id'] as String);

    if (!mounted) return;

    setState(() {
      status['liked_by_me'] = liked;
      status['like_count'] =
          (status['like_count'] as int? ?? 0) + (liked ? 1 : -1);
    });
  }

  Future<void> _repost() async {
    _progressController.stop();

    try {
      await StatusService.repostStatus(_currentStatus);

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

    if (mounted) {
      _progressController.forward();
    }
  }

  Future<void> _openComments() async {
    _progressController.stop();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black87,
      builder: (context) => CommentsSheet(
        statusId: _currentStatus['id'] as String,
      ),
    );

    if (mounted) {
      _progressController.forward();
    }
  }

  Future<void> _reply() async {
    _progressController.stop();

    final controller = TextEditingController();

    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Répondre'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Ta réponse...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );

    if (message != null && message.isNotEmpty) {
      final authorId = _currentStatus['author_id'] as String;

      try {
        final conversationId =
            await MessagingService.createDirectConversation(authorId);

        await MessagingService.sendMessage(
          conversationId: conversationId,
          content: message,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Réponse envoyée.')),
          );
        }
      } catch (_) {
        // Best-effort.
      }
    }

    if (mounted) {
      _progressController.forward();
    }
  }

  Future<void> _delete() async {
    _progressController.stop();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce statut ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await StatusService.deleteStatus(_currentStatus['id'] as String);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    if (mounted) _progressController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final status = _currentStatus;
    final author = status['author'] as Map<String, dynamic>?;
    final isMine = status['author_id'] == StatusService.currentUserId;

    final name =
        (author?['full_name'] as String?)?.trim().isNotEmpty == true
        ? author!['full_name'] as String
        : (author?['username'] as String? ?? 'Utilisateur');

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            GestureDetector(
              onTapUp: (details) {
                final width = MediaQuery.of(context).size.width;
                if (details.globalPosition.dx < width / 3) {
                  _previous();
                } else {
                  _next();
                }
              },
              child: Center(
                child: status['media_type'] == 'video'
                    ? (_videoController?.value.isInitialized == true
                          ? AspectRatio(
                              aspectRatio:
                                  _videoController!.value.aspectRatio,
                              child: VideoPlayer(_videoController!),
                            )
                          : const CircularProgressIndicator())
                    : Image.network(
                        status['media_url'] as String,
                        fit: BoxFit.contain,
                        width: double.infinity,
                      ),
              ),
            ),
            Positioned(
              top: 8,
              left: 10,
              right: 10,
              child: Row(
                children: List.generate(_currentGroup.length, (index) {
                  return Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedBuilder(
                          animation: _progressController,
                          builder: (context, _) {
                            double value;
                            if (index < _statusIndex) {
                              value = 1;
                            } else if (index == _statusIndex) {
                              value = _progressController.value;
                            } else {
                              value = 0;
                            }

                            return FractionallySizedBox(
                              widthFactor: value,
                              child: Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Positioned(
              top: 22,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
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
                        ? const Icon(Icons.person_outline, size: 16)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (status['repost_of_status_id'] != null)
                          Builder(
                            builder: (context) {
                              final original =
                                  status['repost_of_author']
                                      as Map<String, dynamic>?;
                              final originalName =
                                  (original?['full_name'] as String?)
                                          ?.trim()
                                          .isNotEmpty ==
                                      true
                                  ? original!['full_name'] as String
                                  : (original?['username'] as String?);

                              return Text(
                                originalName != null
                                    ? 'Repartagé de $originalName'
                                    : 'Statut repartagé',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  if (isMine)
                    IconButton(
                      onPressed: _delete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                      ),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            if ((status['caption'] as String?)?.trim().isNotEmpty == true)
              Positioned(
                bottom: 90,
                left: 16,
                right: 16,
                child: Text(
                  status['caption'] as String,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                  ),
                ),
              ),
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  if (!isMine)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _reply,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        child: const Text('Répondre'),
                      ),
                    ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: _toggleLike,
                    icon: Icon(
                      status['liked_by_me'] == true
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: status['liked_by_me'] == true
                          ? Colors.redAccent
                          : Colors.white,
                    ),
                  ),
                  Text(
                    '${status['like_count'] ?? 0}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: _openComments,
                    icon: const Icon(
                      Icons.mode_comment_outlined,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    onPressed: _repost,
                    icon: const Icon(
                      Icons.repeat_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CommentsSheet extends StatefulWidget {
  const CommentsSheet({
    super.key,
    required this.statusId,
  });

  final String statusId;
  @override
  State<CommentsSheet> createState() => CommentsSheetState();
}

class CommentsSheetState extends State<CommentsSheet> {
  final _controller = TextEditingController();
  final List<Map<String, dynamic>> _comments = [];

  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final comments = await StatusService.getComments(widget.statusId);

      if (!mounted) return;

      setState(() {
        _comments
          ..clear()
          ..addAll(comments);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    if (_controller.text.trim().isEmpty || _sending) return;

    setState(() => _sending = true);

    final content = _controller.text;
    _controller.clear();

    try {
      await StatusService.addComment(
        statusId: widget.statusId,
        content: content,
      );
      await _load();
    } catch (_) {
      // Best-effort.
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white38,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Commentaires',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white54,
                      ),
                    )
                  : _comments.isEmpty
                  ? const Center(
                      child: Text(
                        'Sois le premier à commenter.',
                        style: TextStyle(color: Colors.white54),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: _comments.length,
                      itemBuilder: (context, index) {
                        final comment = _comments[index];
                        final author =
                            comment['author'] as Map<String, dynamic>?;
                        final name =
                            (author?['full_name'] as String?)
                                    ?.trim()
                                    .isNotEmpty ==
                                true
                            ? author!['full_name'] as String
                            : (author?['username'] as String? ??
                                  'Utilisateur');

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundImage:
                                    (author?['avatar_url'] as String?)
                                            ?.trim()
                                            .isNotEmpty ==
                                        true
                                    ? NetworkImage(
                                        author!['avatar_url'] as String,
                                      )
                                    : null,
                                child:
                                    (author?['avatar_url'] as String?)
                                            ?.trim()
                                            .isNotEmpty !=
                                        true
                                    ? const Icon(Icons.person, size: 14)
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: const TextStyle(
                                      color: Colors.white,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '$name  ',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      TextSpan(
                                        text: comment['content'] as String?,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          hintText: 'Écris un commentaire...',
                          hintStyle: TextStyle(color: Colors.white54),
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: Colors.white24),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
