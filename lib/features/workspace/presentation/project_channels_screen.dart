import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../messaging/presentation/chat_screen.dart';
import '../data/channel_service.dart';

class ProjectChannelsScreen extends StatefulWidget {
  const ProjectChannelsScreen({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectChannelsScreen> createState() => _ProjectChannelsScreenState();
}

class _ProjectChannelsScreenState extends State<ProjectChannelsScreen> {
  final List<Map<String, dynamic>> _channels = [];

  bool _loading = true;
  String? _error;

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
      // Every project always has a "Général" channel — create it on
      // first open if nobody has yet.
      await ChannelService.getOrCreateChannel(
        projectId: widget.projectId,
        channelKey: 'general',
        title: 'Général',
      );

      final channels = await ChannelService.listChannels(widget.projectId);

      if (!mounted) return;

      setState(() {
        _channels
          ..clear()
          ..addAll(channels);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger les discussions.';
      });
    }
  }

  Future<void> _openChannel(Map<String, dynamic> channel) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: channel['conversation_id'] as String,
          title: channel['title'] as String?,
        ),
      ),
    );
  }

  Future<void> _createChannel() async {
    final controller = TextEditingController();

    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nouveau canal'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ex. Design, Marketing, Direction...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Créer'),
          ),
        ],
      ),
    );

    if (title == null || title.isEmpty || !mounted) {
      return;
    }

    try {
      await ChannelService.getOrCreateChannel(
        projectId: widget.projectId,
        channelKey: ChannelService.slugify(title),
        title: title,
      );

      await _load();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de créer ce canal.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Discussion')),
      floatingActionButton: FloatingActionButton(
        onPressed: _createChannel,
        child: const Icon(Icons.add_comment_outlined),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 20),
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

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
      itemCount: _channels.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final channel = _channels[index];
        final isGeneral = channel['channel_key'] == 'general';

        return Material(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(TchakaTheme.radiusMedium),
          child: InkWell(
            onTap: () => _openChannel(channel),
            borderRadius: BorderRadius.circular(TchakaTheme.radiusMedium),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: TchakaTheme.tchakaYellow.withValues(
                        alpha: 0.14,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isGeneral
                          ? Icons.tag_rounded
                          : Icons.forum_outlined,
                      color: TchakaTheme.tchakaYellow,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      channel['title'] as String? ?? '',
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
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
