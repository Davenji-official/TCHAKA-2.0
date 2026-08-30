import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../../matching/presentation/project_matches_screen.dart';
import '../data/project_application_service.dart';
import '../data/project_engagement_service.dart';
import '../data/project_funding_service.dart';
import '../data/project_media_service.dart';
import '../data/project_service.dart';
import '../../safety/presentation/report_dialog.dart';
import '../../safety/data/safety_service.dart';

class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({
    super.key,
    required this.projectId,
  });

  final String projectId;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen>
    with SingleTickerProviderStateMixin {
  static const Color _yellow = Color(0xFFFFD54A);

  Map<String, dynamic>? _project;
  bool _coverUploading = false;
  bool _mediaUploading = false;
  List<Map<String, dynamic>> _projectMedia = [];
  ProjectFundingStats? _fundingStats;
  Map<String, dynamic>? _myApplication;

  bool _loading = true;
  bool _error = false;
  bool _liked = false;
  bool _bookmarked = false;
  bool _likeLoading = false;
  bool _bookmarkLoading = false;
  bool _applicationLoading = false;

  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  bool get _isProjectOwner {
    final creatorId = _project?['creator_id']?.toString();
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id;

    return creatorId != null &&
        creatorId.isNotEmpty &&
        currentUserId != null &&
        creatorId == currentUserId;
  }

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeOutCubic,
      ),
    );

    _loadProject();
    _loadProjectMedia();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadProject() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }

    try {
      final project = await ProjectService.getProject(widget.projectId);

      final liked =
          await ProjectEngagementService.isProjectLiked(
        widget.projectId,
      );

      final bookmarked =
          await ProjectEngagementService.isProjectBookmarked(
        widget.projectId,
      );

      ProjectFundingStats? fundingStats;

      try {
        fundingStats =
            await ProjectFundingService.getStats(
          widget.projectId,
        );
      } catch (_) {
        fundingStats = null;
      }

      Map<String, dynamic>? application;

      try {
        application =
            await ProjectApplicationService.getMyApplication(
          widget.projectId,
        );
      } catch (_) {
        application = null;
      }

      if (!mounted) return;

      setState(() {
        _project = project;
        _liked = liked;
        _bookmarked = bookmarked;
        _fundingStats = fundingStats;
        _myApplication = application;
        _loading = false;
      });

      _animationController
        ..reset()
        ..forward();
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<void> _toggleLike() async {
    if (_likeLoading) return;

    setState(() {
      _likeLoading = true;
    });

    try {
      final liked =
          await ProjectEngagementService.toggleProjectLike(
        projectId: widget.projectId,
      );

      if (!mounted) return;

      setState(() {
        _liked = liked;
        _likeLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _likeLoading = false;
      });

      _showMessage('Connecte-toi pour aimer ce projet.');
    }
  }

  Future<void> _toggleBookmark() async {
    if (_bookmarkLoading) return;

    setState(() {
      _bookmarkLoading = true;
    });

    try {
      final bookmarked =
          await ProjectEngagementService.toggleProjectBookmark(
        projectId: widget.projectId,
      );

      if (!mounted) return;

      setState(() {
        _bookmarked = bookmarked;
        _bookmarkLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _bookmarkLoading = false;
      });

      _showMessage(
        'Connecte-toi pour enregistrer ce projet.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          Theme.of(context).scaffoldBackgroundColor,
      body: _loading
          ? _buildLoading()
          : _error
              ? _buildError()
              : _buildContent(),
    );
  }

  Widget _buildLoading() {
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          title: const Text('Projet'),
          leading: IconButton(
            onPressed: () {
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _skeleton(
                height: 230,
                radius: 24,
              ),
              const SizedBox(height: 20),
              _skeleton(
                height: 24,
                width: 210,
              ),
              const SizedBox(height: 12),
              _skeleton(
                height: 18,
                width: 130,
              ),
              const SizedBox(height: 24),
              _skeleton(height: 100),
              const SizedBox(height: 18),
              _skeleton(height: 120),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _skeleton({
    required double height,
    double? width,
    double radius = 14,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius:
                    BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.cloud_off_outlined,
                color: _yellow,
                size: 36,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Impossible de charger ce projet.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _loadProject,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final project = _project!;

    final title =
        project['title']?.toString() ??
            'Projet sans titre';

    final description =
        project['description']?.toString();

    final problem =
        project['problem_statement']?.toString();

    final solution =
        project['solution_description']?.toString();

    final category =
        project['category']?.toString();

    final coverImageUrl =
        project['cover_image_url']?.toString();

    final status =
        project['status']?.toString();

    final visibility =
        project['visibility']?.toString();

    final country =
        project['country']?.toString();

    final city =
        project['city']?.toString();

    final teamSize =
        project['team_size'];

    final fallbackFundingGoal =
        project['funding_goal'];

    final fallbackCurrency =
        project['funding_currency']?.toString();

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: CustomScrollView(
          physics:
              const BouncingScrollPhysics(),
          slivers: [
            _buildAppBar(
              title,
              coverImageUrl,
              project['creator_id']?.toString(),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                20,
                24,
                20,
                48,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _buildStatus(status),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(
                          fontWeight:
                              FontWeight.w900,
                          height: 1.1,
                        ),
                  ),
                  if (category != null &&
                      category.trim().isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.only(
                        top: 14,
                      ),
                      child: Align(
                        alignment:
                            Alignment.centerLeft,
                        child: _buildCategory(
                          category,
                        ),
                      ),
                    ),
                  if (country != null ||
                      city != null)
                    _buildLocation(
                      city,
                      country,
                    ),
                  const SizedBox(height: 24),
                  _buildActionBar(),
                  const SizedBox(height: 30),
                  _buildProjectMediaSection(),
                  const SizedBox(height: 34),
                  _buildSectionTitle(
                    'À propos du projet',
                  ),
                  const SizedBox(height: 10),
                  _buildTextBlock(
                    description,
                    'Aucune description disponible '
                    'pour le moment.',
                  ),
                  if (problem != null &&
                      problem.trim().isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _buildSectionTitle(
                      'Le problème',
                    ),
                    const SizedBox(height: 10),
                    _buildTextBlock(
                      problem,
                      'Aucun problème renseigné.',
                    ),
                  ],
                  if (solution != null &&
                      solution.trim().isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _buildSectionTitle(
                      'La solution',
                    ),
                    const SizedBox(height: 10),
                    _buildTextBlock(
                      solution,
                      'Aucune solution renseignée.',
                    ),
                  ],
                  const SizedBox(height: 28),
                  _buildProjectStats(
                    teamSize,
                    visibility,
                  ),
                  const SizedBox(height: 18),
                  _buildFundingCard(
                    fallbackFundingGoal,
                    fallbackCurrency,
                  ),
                  const SizedBox(height: 28),
                  _buildProjectOwnerActions(),
                  _buildTalentMatchesButton(),
                  if (!_isProjectOwner) ...[
                    const SizedBox(height: 14),
                    _buildCollaborateButton(),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
    Widget _buildAppBar(
    String title,
    String? imageUrl,
    String? creatorId,
  ) {
    return SliverAppBar(
      expandedHeight: 270,
      pinned: true,
      stretch: true,
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      leading: IconButton(
        onPressed: () {
          Navigator.of(context).pop();
        },
        icon: const Icon(Icons.arrow_back),
      ),
      actions: [
        PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'report') {
              await ReportDialog.show(context, projectId: widget.projectId);
            } else if (value == 'block' && creatorId != null && creatorId.isNotEmpty) {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Bloquer le créateur ?'),
                  content: const Text('Ses contenus ne seront plus proposés et les nouveaux échanges avec lui seront bloqués.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Bloquer')),
                  ],
                ),
              );
              if (confirmed == true) {
                try {
                  await SafetyService.blockUser(creatorId);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Créateur bloqué.')));
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Blocage impossible : $e')));
                  }
                }
              }
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'report',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.flag_outlined),
                title: Text('Signaler le projet'),
              ),
            ),
            if (creatorId != null && creatorId.isNotEmpty && creatorId != Supabase.instance.client.auth.currentUser?.id)
              const PopupMenuItem(
                value: 'block',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.block_outlined),
                  title: Text('Bloquer le créateur'),
                ),
              ),
          ],
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding:
            const EdgeInsetsDirectional.only(
          start: 56,
          bottom: 16,
          end: 56,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            shadows: [
              Shadow(
                blurRadius: 8,
                color: Colors.black,
              ),
            ],
          ),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            _buildCover(imageUrl),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(
                      alpha: 0.12,
                    ),
                    Colors.black.withValues(
                      alpha: 0.75,
                    ),
                  ],
                ),
              ),
            ),
            if (_isProjectOwner)
              Positioned(
                right: 12,
                top: 50,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Changer la photo de couverture',
                    onPressed: _coverUploading
                        ? null
                        : _showCoverPickerSheet,
                    icon: _coverUploading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _yellow,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt_outlined,
                            color: _yellow,
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadProjectMedia() async {
    try {
      final media = await ProjectMediaService.getProjectMedia(widget.projectId);
      if (mounted) setState(() => _projectMedia = media);
    } catch (_) {}
  }

  Future<void> _pickAndUploadProjectMedia(ImageSource source, String mediaType) async {
    if (_mediaUploading) return;
    final picker = ImagePicker();
    XFile? picked;
    try {
      picked = mediaType == 'video'
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 5))
          : await picker.pickImage(source: source, imageQuality: 88, maxWidth: 2200);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’accéder à la caméra ou à la galerie.')));
      return;
    }
    if (picked == null || !mounted) return;
    setState(() => _mediaUploading = true);
    try {
      final bytes = await picked!.readAsBytes();
      final mime = picked!.mimeType ?? (mediaType == 'video' ? 'video/mp4' : 'image/jpeg');
      final path = await ProjectMediaService.uploadProjectMedia(
        projectId: widget.projectId,
        bytes: bytes,
        fileName: picked!.name,
        mimeType: mime,
      );
      await ProjectMediaService.createProjectMedia(
        projectId: widget.projectId,
        storagePath: path,
        mimeType: mime,
        fileSizeBytes: bytes.length,
        sortOrder: _projectMedia.length,
      );
      await _loadProjectMedia();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Média ajouté au projet.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’ajouter ce média.')));
    } finally {
      if (mounted) setState(() => _mediaUploading = false);
    }
  }

  Future<void> _showProjectMediaPicker() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 4), child: Text('Ajouter un média', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          for (final type in ['image', 'video']) ...[
            ListTile(leading: Icon(type == 'image' ? Icons.photo_camera_outlined : Icons.videocam_outlined), title: Text(type == 'image' ? 'Photo' : 'Vidéo'), onTap: () => Navigator.pop(context, '$type:camera')),
            ListTile(leading: Icon(type == 'image' ? Icons.photo_library_outlined : Icons.video_library_outlined), title: Text(type == 'image' ? 'Photo depuis la galerie' : 'Vidéo depuis la galerie'), onTap: () => Navigator.pop(context, '$type:gallery')),
          ],
        ]),
      ),
    );
    if (choice == null) return;
    final parts = choice.split(':');
    await _pickAndUploadProjectMedia(parts[1] == 'camera' ? ImageSource.camera : ImageSource.gallery, parts[0]);
  }

  Widget _buildProjectMediaSection() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _buildSectionTitle('Médias du projet')),
        if (_isProjectOwner) IconButton(onPressed: _mediaUploading ? null : _showProjectMediaPicker, tooltip: 'Ajouter une photo ou une vidéo', icon: _mediaUploading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_a_photo_outlined)),
      ]),
      if (_projectMedia.isEmpty)
        Text(_isProjectOwner ? 'Ajoute des photos ou vidéos prises avec ta caméra ou choisies depuis ton appareil.' : 'Aucun média supplémentaire pour ce projet.', style: Theme.of(context).textTheme.bodyMedium)
      else
        SizedBox(height: 150, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: _projectMedia.length, separatorBuilder: (_, __) => const SizedBox(width: 10), itemBuilder: (context, index) {
          final item = _projectMedia[index];
          final url = ProjectMediaService.getPublicUrl(item['storage_path'].toString());
          final isVideo = item['media_type']?.toString() == 'video';
          return InkWell(
            onTap: () => _openProjectMedia(url, isVideo),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 220,
                child: isVideo
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(color: Colors.black87),
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              size: 56,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const ColoredBox(
                          color: Colors.black12,
                          child: Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
              ),
            ),
          );
        })),
    ]);
  }

  Future<void> _openProjectMedia(String url, bool isVideo) async {
    if (!isVideo) {
      await showDialog<void>(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url, fit: BoxFit.contain))));
      return;
    }
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      if (!mounted) { controller.dispose(); return; }
      await showDialog<void>(context: context, builder: (_) => Dialog(child: AspectRatio(aspectRatio: controller.value.aspectRatio, child: _NetworkVideoPlayer(controller: controller))));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _pickAndUploadCover(ImageSource source) async {
    if (_coverUploading) return;

    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );

    if (picked == null || !mounted) return;

    setState(() {
      _coverUploading = true;
    });

    try {
      final bytes = await picked.readAsBytes();

      final storagePath = await ProjectMediaService.uploadProjectImage(
        projectId: widget.projectId,
        bytes: bytes,
        fileName: picked.name,
        mimeType: picked.mimeType ?? 'image/jpeg',
      );

      final publicUrl = ProjectMediaService.getPublicUrl(storagePath);

      await ProjectService.updateProject(
        projectId: widget.projectId,
        coverImageUrl: publicUrl,
      );

      if (!mounted) return;

      setState(() {
        _project = {
          ...?_project,
          'cover_image_url': publicUrl,
        };
        _coverUploading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _coverUploading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de mettre à jour la photo.'),
        ),
      );
    }
  }

  Future<void> _showCoverPickerSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir depuis la galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source != null) {
      _pickAndUploadCover(source);
    }
  }

  Widget _buildCover(String? imageUrl) {
    if (imageUrl == null ||
        imageUrl.trim().isEmpty) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Icon(
            Icons.rocket_launch_outlined,
            size: 68,
            color: _yellow,
          ),
        ),
      );
    }

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      errorBuilder:
          (context, error, stackTrace) {
        return Container(
          color: Colors.black,
          child: const Center(
            child: Icon(
              Icons.image_not_supported_outlined,
              size: 52,
              color: _yellow,
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatus(String? status) {
    final published =
        status?.toLowerCase() == 'published';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: _yellow,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _yellow.withValues(
                  alpha: 0.45,
                ),
                blurRadius: 10,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          published
              ? 'PROJET PUBLIÉ'
              : 'PROJET',
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
        ),
      ],
    );
  }

  Widget _buildCategory(String category) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: _yellow,
        borderRadius:
            BorderRadius.circular(30),
      ),
      child: Text(
        category,
        style: const TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildLocation(
    String? city,
    String? country,
  ) {
    final parts = <String>[];

    if (city != null &&
        city.trim().isNotEmpty) {
      parts.add(city.trim());
    }

    if (country != null &&
        country.trim().isNotEmpty) {
      parts.add(country.trim());
    }

    if (parts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          const Icon(
            Icons.location_on_outlined,
            size: 18,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              parts.join(' · '),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionBar() {
    return Row(
      children: [
        Expanded(
          child: _actionButton(
            icon: _liked
                ? Icons.favorite
                : Icons.favorite_border,
            label: _liked
                ? 'Aimé'
                : 'J’aime',
            active: _liked,
            loading: _likeLoading,
            onPressed: _toggleLike,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _actionButton(
            icon: _bookmarked
                ? Icons.bookmark
                : Icons.bookmark_border,
            label: _bookmarked
                ? 'Enregistré'
                : 'Enregistrer',
            active: _bookmarked,
            loading: _bookmarkLoading,
            onPressed: _toggleBookmark,
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required bool active,
    required bool loading,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed:
          loading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        padding:
            const EdgeInsets.symmetric(
          vertical: 14,
        ),
        side: BorderSide(
          color: active
              ? _yellow
              : Theme.of(context)
                  .colorScheme
                  .outline,
        ),
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(16),
        ),
      ),
      icon: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child:
                  CircularProgressIndicator(
                strokeWidth: 2,
              ),
            )
          : Icon(
              icon,
              color: active ? _yellow : null,
            ),
      label: Text(label),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 23,
          decoration: BoxDecoration(
            color: _yellow,
            borderRadius:
                BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextBlock(
    String? value,
    String fallback,
  ) {
    final hasValue =
        value?.trim().isNotEmpty == true;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest,
        borderRadius:
            BorderRadius.circular(18),
      ),
      child: Text(
        hasValue ? value!.trim() : fallback,
        style: Theme.of(context)
            .textTheme
            .bodyLarge
            ?.copyWith(
              height: 1.6,
            ),
      ),
    );
  }

  Widget _buildProjectStats(
    dynamic teamSize,
    String? visibility,
  ) {
    final count = teamSize is num
        ? teamSize.toInt()
        : 1;

    final publicProject =
        visibility?.toLowerCase() == 'public';

    return Row(
      children: [
        Expanded(
          child: _statCard(
            icon: Icons.groups_outlined,
            title: 'Équipe',
            value:
                '$count membre${count > 1 ? 's' : ''}',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _statCard(
            icon: publicProject
                ? Icons.public
                : Icons.lock_outline,
            title: 'Visibilité',
            value: publicProject
                ? 'Public'
                : 'Privé',
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest,
        borderRadius:
            BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius:
                  BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              color: _yellow,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .bodySmall,
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildFundingCard(
    dynamic fallbackGoal,
    String? fallbackCurrency,
  ) {
    final stats = _fundingStats;

    if (stats == null) {
      return _buildFallbackFundingCard(
        fallbackGoal,
        fallbackCurrency,
      );
    }

    final progress =
        (stats.progressPercent / 100)
            .clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius:
            BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _yellow.withValues(
              alpha: 0.10,
            ),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _yellow,
                  borderRadius:
                      BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.black,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'FINANCEMENT DU PROJET',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Text(
                '${stats.progressPercent.toStringAsFixed(0)} %',
                style: const TextStyle(
                  color: _yellow,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            '${stats.formattedCollectedAmount} '
            '${stats.currency}',
            style: const TextStyle(
              color: _yellow,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'collectés sur '
            '${stats.formattedGoalAmount} '
            '${stats.currency}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(
              begin: 0,
              end: progress,
            ),
            duration:
                const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder:
                (context, animatedValue, child) {
              return ClipRRect(
                borderRadius:
                    BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: animatedValue,
                  minHeight: 11,
                  backgroundColor:
                      Colors.white12,
                  valueColor:
                      const AlwaysStoppedAnimation(
                    _yellow,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _fundingMiniStat(
                  Icons.savings_outlined,
                  'Restant',
                  '${stats.formattedRemainingAmount} '
                      '${stats.currency}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _fundingMiniStat(
                  Icons.people_outline,
                  'Contributeurs',
                  '${stats.contributorCount}',
                ),
              ),
            ],
          ),
          if (stats.hasReachedGoal) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              decoration: BoxDecoration(
                color: _yellow.withValues(
                  alpha: 0.12,
                ),
                borderRadius:
                    BorderRadius.circular(13),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: _yellow,
                    size: 19,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Objectif de financement atteint.',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fundingMiniStat(
    IconData icon,
    String label,
    String value,
  ) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(
          alpha: 0.07,
        ),
        borderRadius:
            BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: _yellow,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  overflow:
                      TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackFundingCard(
    dynamic fundingGoal,
    String? currency,
  ) {
    double? amount;

    if (fundingGoal is num) {
      amount = fundingGoal.toDouble();
    } else {
      amount = double.tryParse(
        fundingGoal?.toString() ?? '',
      );
    }

    if (amount == null) {
      return const SizedBox.shrink();
    }

    final currencyLabel =
        currency?.trim().isNotEmpty == true
            ? currency!.trim().toUpperCase()
            : 'USD';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius:
            BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _yellow,
              borderRadius:
                  BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.black,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Text(
                  'Objectif de financement',
                  style: TextStyle(
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatAmount(amount)} '
                  '$currencyLabel',
                  style: const TextStyle(
                    color: _yellow,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatAmount(double amount) {
    return amount.round().toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => ' ',
        );
  }
    Widget _buildProjectOwnerActions() {
    if (!_isProjectOwner) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      height: 58,
      child: OutlinedButton.icon(
        onPressed: () {
          context.push(
            '/projects/${widget.projectId}/applications',
          );
        },
        style: OutlinedButton.styleFrom(
          foregroundColor: _yellow,
          side: const BorderSide(
            color: _yellow,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(17),
          ),
        ),
        icon: const Icon(
          Icons.people_alt_outlined,
        ),
        label: const Text(
          'Gérer les candidatures',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildTalentMatchesButton() {
    if (!_isProjectOwner) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: OutlinedButton.icon(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ProjectMatchesScreen(
                  projectId: widget.projectId,
                ),
              ),
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: _yellow,
            side: const BorderSide(
              color: _yellow,
              width: 1.5,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          icon: const Icon(Icons.auto_awesome_outlined),
          label: const Text(
            'Talents recommandés',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCollaborateButton() {
    final status =
        _myApplication?['status']
            ?.toString()
            .toLowerCase();

    if (status == 'accepted') {
      return _buildApplicationStatus(
        icon: Icons.verified_outlined,
        title: 'Collaboration acceptée',
        message:
            'Ta candidature a été acceptée.',
      );
    }

    if (status == 'rejected') {
      return _buildApplicationStatus(
        icon: Icons.info_outline,
        title: 'Candidature refusée',
        message:
            'Ta candidature a été refusée.',
      );
    }

    if (status == 'pending' ||
        status == 'reviewing') {
      return _buildApplicationStatus(
        icon: Icons.hourglass_empty,
        title: 'Candidature en cours',
        message:
            'Ta candidature est actuellement '
            'en cours d’examen.',
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton.icon(
        onPressed: _applicationLoading
            ? null
            : _openApplicationSheet,
        style: ElevatedButton.styleFrom(
          backgroundColor: _yellow,
          foregroundColor: Colors.black,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(17),
          ),
        ),
        icon: _applicationLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child:
                    CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              )
            : const Icon(
                Icons.handshake_outlined,
              ),
        label: Text(
          _applicationLoading
              ? 'Envoi...'
              : 'Collaborer',
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildApplicationStatus({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius:
            BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _yellow,
              borderRadius:
                  BorderRadius.circular(14),
            ),
            child: Icon(
              icon,
              color: Colors.black,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white70,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openApplicationSheet() async {
    final roleController =
        TextEditingController();

    final messageController =
        TextEditingController();

    final formKey =
        GlobalKey<FormState>();

    try {
      final submitted =
          await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(
                sheetContext,
              ).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(sheetContext)
                    .scaffoldBackgroundColor,
                borderRadius:
                    const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.fromLTRB(
                    22,
                    12,
                    22,
                    24,
                  ),
                  child: Form(
                    key: formKey,
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 5,
                            decoration:
                                BoxDecoration(
                              color: Theme.of(
                                sheetContext,
                              )
                                  .colorScheme
                                  .outline,
                              borderRadius:
                                  BorderRadius
                                      .circular(20),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration:
                                  BoxDecoration(
                                color: Colors.black,
                                borderRadius:
                                    BorderRadius
                                        .circular(15),
                              ),
                              child: const Icon(
                                Icons
                                    .handshake_outlined,
                                color: _yellow,
                              ),
                            ),
                            const SizedBox(width: 13),
                            const Expanded(
                              child: Text(
                                'Proposer sa collaboration',
                                style: TextStyle(
                                  fontSize: 21,
                                  fontWeight:
                                      FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Présente ce que tu peux '
                          'apporter à ce projet.',
                          style: Theme.of(
                            sheetContext,
                          )
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: Theme.of(
                                  sheetContext,
                                )
                                    .colorScheme
                                    .onSurfaceVariant,
                                height: 1.4,
                              ),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: roleController,
                          textInputAction:
                              TextInputAction.next,
                          decoration:
                              InputDecoration(
                            labelText:
                                'Rôle souhaité',
                            hintText:
                                'Ex. Développeur Flutter',
                            prefixIcon:
                                const Icon(
                              Icons.badge_outlined,
                            ),
                            border:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(16),
                            ),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Indique le rôle souhaité.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller:
                              messageController,
                          minLines: 5,
                          maxLines: 8,
                          maxLength: 1200,
                          decoration:
                              InputDecoration(
                            labelText:
                                'Message de motivation',
                            hintText:
                                'Explique pourquoi tu souhaites '
                                'rejoindre le projet...',
                            alignLabelWithHint: true,
                            prefixIcon:
                                const Padding(
                              padding:
                                  EdgeInsets.only(
                                bottom: 72,
                              ),
                              child: Icon(
                                Icons
                                    .description_outlined,
                              ),
                            ),
                            border:
                                OutlineInputBorder(
                              borderRadius:
                                  BorderRadius
                                      .circular(16),
                            ),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().length <
                                    10) {
                              return 'Le message doit contenir au moins 10 caractères.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed:
                                _applicationLoading
                                    ? null
                                    : () async {
                                        if (!formKey
                                            .currentState!
                                            .validate()) {
                                          return;
                                        }

                                        setState(() {
                                          _applicationLoading =
                                              true;
                                        });

                                        try {
                                          final application =
                                              await ProjectApplicationService
                                                  .submitApplication(
                                            projectId:
                                                widget.projectId,
                                            proposedRole:
                                                roleController
                                                    .text,
                                            coverMessage:
                                                messageController
                                                    .text,
                                          );

                                          if (!mounted ||
                                              !sheetContext
                                                  .mounted) {
                                            return;
                                          }

                                          setState(() {
                                            _myApplication =
                                                application;
                                            _applicationLoading =
                                                false;
                                          });

                                          Navigator.of(
                                            sheetContext,
                                          ).pop(true);
                                        } catch (error) {
                                          if (!mounted) {
                                            return;
                                          }

                                          setState(() {
                                            _applicationLoading =
                                                false;
                                          });

                                          _showMessage(
                                            _applicationErrorMessage(
                                              error,
                                            ),
                                          );
                                        }
                                      },
                            style:
                                ElevatedButton.styleFrom(
                              backgroundColor:
                                  _yellow,
                              foregroundColor:
                                  Colors.black,
                              elevation: 0,
                              shape:
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius
                                        .circular(16),
                              ),
                            ),
                            icon: _applicationLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color:
                                          Colors.black,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_outlined,
                                  ),
                            label: Text(
                              _applicationLoading
                                  ? 'Envoi...'
                                  : 'Envoyer ma candidature',
                              style:
                                  const TextStyle(
                                fontWeight:
                                    FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );

      if (submitted == true && mounted) {
        _showMessage(
          'Ta candidature a été envoyée avec succès.',
        );
      }
    } finally {
      roleController.dispose();
      messageController.dispose();

      if (mounted && _applicationLoading) {
        setState(() {
          _applicationLoading = false;
        });
      }
    }
  }

  String _applicationErrorMessage(
    Object error,
  ) {
    final text = error.toString().toLowerCase();

    if (text.contains('already') ||
        text.contains('duplicate') ||
        text.contains('unique')) {
      return 'Tu as déjà envoyé une candidature '
          'pour ce projet.';
    }

    if (text.contains('connect') ||
        text.contains('auth')) {
      return 'Connecte-toi pour proposer '
          'ta collaboration.';
    }

    return 'Impossible d’envoyer la candidature. '
        'Réessaie.';
  }
}


class _NetworkVideoPlayer extends StatefulWidget {
  const _NetworkVideoPlayer({required this.controller});
  final VideoPlayerController controller;
  @override
  State<_NetworkVideoPlayer> createState() => _NetworkVideoPlayerState();
}
class _NetworkVideoPlayerState extends State<_NetworkVideoPlayer> {
  @override
  void initState() { super.initState(); widget.controller.play(); }
  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
    AspectRatio(aspectRatio: widget.controller.value.aspectRatio, child: VideoPlayer(widget.controller)),
    IconButton(onPressed: () { setState(() { widget.controller.value.isPlaying ? widget.controller.pause() : widget.controller.play(); }); }, icon: Icon(widget.controller.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 64, color: Colors.white)),
  ]);
}
