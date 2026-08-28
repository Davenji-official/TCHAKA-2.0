import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../projects/data/project_engagement_service.dart';
import '../../projects/data/project_service.dart';
import '../../projects/presentation/project_detail_screen.dart';
import '../data/follow_service.dart';
import '../data/skill_service.dart';
import '../../safety/data/safety_service.dart';
import '../../safety/presentation/report_dialog.dart';
import 'follow_list_screen.dart';
import '../../reputation/data/reputation_service.dart';
import 'settings_screen.dart';
import 'skills_screen.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({
    super.key,
    this.userId,
  });

  final String? userId;

  @override
  State<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState
    extends State<PublicProfileScreen> {
  final SupabaseClient _client =
      Supabase.instance.client;

  Map<String, dynamic>? _profile;

  List<Map<String, dynamic>> _skills = [];
  List<Map<String, dynamic>> _projects = [];

  bool _loading = true;
  bool _skillsLoading = true;
  bool _projectsLoading = true;

  bool _following = false;
  bool _followLoading = false;
  bool _blocked = false;
  bool _blockLoading = false;

  Map<String, dynamic>? _stats;
  Map<String, dynamic>? _reputation;

  String? _error;

  String? get _profileId =>
      widget.userId ??
      _client.auth.currentUser?.id;

  bool get _isOwnProfile {
    final currentUserId =
        _client.auth.currentUser?.id;

    return currentUserId != null &&
        _profileId != null &&
        currentUserId == _profileId;
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _skillsLoading = true;
        _projectsLoading = true;
        _error = null;
      });
    }

    try {
      final profileId = _profileId;

      if (profileId == null) {
        throw Exception(
          'Utilisateur non connecté.',
        );
      }

      final response = await _client
          .from('public_profiles')
          .select()
          .eq('id', profileId)
          .maybeSingle();

      if (!mounted) return;

      if (response == null) {
        setState(() {
          _profile = null;
          _skills = [];
          _projects = [];
          _loading = false;
          _skillsLoading = false;
          _projectsLoading = false;
        });
        return;
      }

      var following = false;
      var blocked = false;

      if (!_isOwnProfile) {
        following = await ProjectEngagementService.isFollowingCreator(profileId);
        blocked = await SafetyService.isBlocked(profileId);
      }

      if (!mounted) return;

      setState(() {
        _profile = response;
        _following = following;
        _blocked = blocked;
        _loading = false;
      });

      await Future.wait([
        _loadSkills(profileId),
        _loadProjects(profileId),
        _loadStats(profileId),
        _loadReputation(profileId),
      ]);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _skillsLoading = false;
        _projectsLoading = false;
        _error =
            'Impossible de charger ce profil.';
      });
    }
  }

  Future<void> _loadStats(String profileId) async {
    try {
      final stats = await FollowService.getActivityStats(profileId);

      if (!mounted) return;

      setState(() {
        _stats = stats;
      });
    } catch (_) {
      // Non-critical: the profile still renders without counts.
    }
  }

  Future<void> _loadReputation(String profileId) async {
    try {
      final reputation = await ReputationService.getProfileReputation(profileId);
      if (!mounted) return;
      setState(() => _reputation = reputation);
    } catch (_) {
      // Non-critical: profile remains usable without reputation data.
    }
  }

  Future<void> _loadSkills(
    String profileId,
  ) async {
    if (mounted) {
      setState(() {
        _skillsLoading = true;
      });
    }

    try {
      final skills =
          await SkillService.getUserSkills(
        profileId,
      );

      if (!mounted) return;

      setState(() {
        _skills = skills;
        _skillsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _skills = [];
        _skillsLoading = false;
      });
    }
  }

  Future<void> _loadProjects(
    String profileId,
  ) async {
    if (mounted) {
      setState(() {
        _projectsLoading = true;
      });
    }

    try {
      final projects =
          await ProjectService
              .getPublicProjectsByCreator(
        profileId,
      );

      if (!mounted) return;

      setState(() {
        _projects = projects;
        _projectsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _projects = [];
        _projectsLoading = false;
      });
    }
  }
    Future<void> _toggleFollow() async {
    final profileId = _profileId;

    if (profileId == null ||
        _isOwnProfile ||
        _followLoading) {
      return;
    }

    setState(() {
      _followLoading = true;
    });

    try {
      final following =
          await ProjectEngagementService
              .toggleCreatorFollow(
        creatorId: profileId,
      );

      if (!mounted) return;

      setState(() {
        _following = following;
        _followLoading = false;

        if (_stats != null) {
          final current =
              (_stats!['followers_count'] as num?)?.toInt() ?? 0;
          final updated = current + (following ? 1 : -1);

          _stats = {
            ..._stats!,
            'followers_count': updated < 0 ? 0 : updated,
          };
        }
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _followLoading = false;
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible de modifier le suivi.',
          ),
        ),
      );
    }
  }

  Future<void> _reportProfile() async {
    final id = _profileId;
    if (id == null || _isOwnProfile) return;
    await ReportDialog.show(context, profileId: id);
  }

  Future<void> _toggleBlockProfile() async {
    final id = _profileId;
    if (id == null || _isOwnProfile || _blockLoading) return;

    final shouldBlock = !_blocked;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(shouldBlock ? 'Bloquer cet utilisateur ?' : 'Débloquer cet utilisateur ?'),
        content: Text(shouldBlock
            ? 'Ses contenus ne seront plus proposés et vous ne pourrez plus échanger avec lui tant que le blocage est actif.'
            : 'Cet utilisateur pourra de nouveau apparaître dans vos découvertes et vos échanges pourront reprendre.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(shouldBlock ? 'Bloquer' : 'Débloquer')),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _blockLoading = true);
    try {
      if (shouldBlock) {
        await SafetyService.blockUser(id);
      } else {
        await SafetyService.unblockUser(id);
      }
      if (!mounted) return;
      setState(() => _blocked = shouldBlock);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(shouldBlock ? 'Utilisateur bloqué.' : 'Utilisateur débloqué.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action impossible : $e')),
      );
    } finally {
      if (mounted) setState(() => _blockLoading = false);
    }
  }

  Future<void> _openSkills() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const SkillsScreen(),
      ),
    );

    if (!mounted) return;

    final profileId = _profileId;

    if (profileId != null) {
      await _loadSkills(profileId);
    }
  }

  String _skillName(
    Map<String, dynamic> skill,
  ) {
    final data = skill['skills'];

    if (data is Map<String, dynamic>) {
      return data['name']?.toString() ??
          'Compétence';
    }

    return 'Compétence';
  }

  String? _skillCategory(
    Map<String, dynamic> skill,
  ) {
    final data = skill['skills'];

    if (data is Map<String, dynamic>) {
      final category =
          data['category']?.toString();

      if (category != null &&
          category.trim().isNotEmpty) {
        return category;
      }
    }

    return null;
  }

  int _skillProficiency(
    Map<String, dynamic> skill,
  ) {
    final value = skill['proficiency'];

    if (value is num) {
      return value.clamp(1, 5).toInt();
    }

    return 1;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil'),
        actions: [
          if (_isOwnProfile)
            IconButton(
              tooltip: 'Paramètres',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.settings_outlined),
            )
          else
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'report') _reportProfile();
                if (value == 'block') _toggleBlockProfile();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'report',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.flag_outlined),
                    title: Text('Signaler'),
                  ),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.block_outlined),
                    title: Text(_blocked ? 'Débloquer' : 'Bloquer'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadProfile,
        child: _loading
            ? _buildLoading()
            : _error != null
                ? _buildError()
                : _buildProfile(),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 24),
        const Center(
          child: CircleAvatar(
            radius: 52,
            child: CircularProgressIndicator(
              strokeWidth: 2,
            ),
          ),
        ),
        const SizedBox(height: 24),
        _loadingLine(width: 180),
        const SizedBox(height: 12),
        _loadingLine(width: 120),
        const SizedBox(height: 24),
        _loadingBox(height: 80),
        const SizedBox(height: 24),
        _loadingBox(height: 56),
      ],
    );
  }

  Widget _loadingLine({
    required double width,
  }) {
    return Center(
      child: Container(
        width: width,
        height: 16,
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          borderRadius:
              BorderRadius.circular(20),
        ),
      ),
    );
  }

  Widget _loadingBox({
    required double height,
  }) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest,
        borderRadius:
            BorderRadius.circular(20),
      ),
    );
  }

  Widget _buildError() {
    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 120),
        Icon(
          Icons.cloud_off_outlined,
          size: 56,
          color: Theme.of(context)
              .colorScheme
              .error,
        ),
        const SizedBox(height: 16),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleMedium,
        ),
        const SizedBox(height: 20),
        Center(
          child: FilledButton.icon(
            onPressed: _loadProfile,
            icon: const Icon(Icons.refresh),
            label:
                const Text('Réessayer'),
          ),
        ),
      ],
    );
  }
    Widget _buildProfile() {
    final profile = _profile;

    if (profile == null) {
      return ListView(
        physics:
            const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 120),
          Icon(
            Icons.person_off_outlined,
            size: 56,
          ),
          SizedBox(height: 16),
          Text(
            'Profil introuvable.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    final username =
        profile['username']?.toString();

    final fullName =
        profile['full_name']?.toString();

    final avatarUrl =
        profile['avatar_url']?.toString();

    final bio =
        profile['bio']?.toString();

    final country =
        profile['country']?.toString();

    final city =
        profile['city']?.toString();

    final isVerified =
        profile['is_verified'] == true;

    final isPremium =
        profile['is_premium'] == true;

    final displayName =
        fullName?.trim().isNotEmpty == true
            ? fullName!
            : 'Utilisateur TCHAKA';

    final hasLocation =
        country?.trim().isNotEmpty == true ||
        city?.trim().isNotEmpty == true;

    final location = [
      if (country?.trim().isNotEmpty == true)
        country!,
      if (city?.trim().isNotEmpty == true)
        city!,
    ].join(' · ');

    return ListView(
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        24,
        24,
        24,
        40,
      ),
      children: [
        Center(
          child: CircleAvatar(
            radius: 58,
            backgroundImage:
                avatarUrl?.trim().isNotEmpty == true
                    ? NetworkImage(avatarUrl!)
                    : null,
            child:
                avatarUrl?.trim().isNotEmpty != true
                    ? const Icon(
                        Icons.person_outline,
                        size: 52,
                      )
                    : null,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment:
              MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                displayName,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall,
              ),
            ),
            if (isVerified) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.verified,
                size: 21,
                color: Theme.of(context)
                    .colorScheme
                    .primary,
              ),
            ],
            if (isPremium) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.workspace_premium,
                size: 21,
                color: Theme.of(context)
                    .colorScheme
                    .primary,
              ),
            ],
          ],
        ),
        if (username?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            '@${username!.trim()}',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium,
          ),
        ],
        if (bio?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 18),
          Text(
            bio!,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyLarge,
          ),
        ],
        if (hasLocation) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment:
                MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 18,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  location,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
        if (_stats != null) ...[
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StatCounter(
                count: (_stats!['followers_count'] as num?)
                        ?.toInt() ??
                    0,
                label: 'Abonnés',
                onTap: () {
                  final id = _profileId;
                  if (id == null) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FollowListScreen(
                        profileId: id,
                        mode: FollowListMode.followers,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 28),
              _StatCounter(
                count: (_stats!['following_count'] as num?)
                        ?.toInt() ??
                    0,
                label: 'Abonnements',
                onTap: () {
                  final id = _profileId;
                  if (id == null) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FollowListScreen(
                        profileId: id,
                        mode: FollowListMode.following,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
        if (_reputation != null) ...[
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.star_rounded, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Réputation',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${((_reputation!['average_rating'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} / 5 · ${(_reputation!['total_reviews'] as num?)?.toInt() ?? 0} évaluation${((_reputation!['total_reviews'] as num?)?.toInt() ?? 0) > 1 ? 's' : ''}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 28),
        if (!_isOwnProfile)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _followLoading
                      ? null
                      : _toggleFollow,
                  icon: _followLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child:
                              CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          _following
                              ? Icons
                                  .person_remove_alt_1
                              : Icons
                                  .person_add_alt_1,
                        ),
                  label: Text(
                    _following
                        ? 'Ne plus suivre'
                        : 'Suivre',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.share_outlined,
                  ),
                  label:
                      const Text('Partager'),
                ),
              ),
            ],
          ),
        if (_blocked) ...[
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.block_outlined),
              title: const Text('Utilisateur bloqué'),
              subtitle: const Text('Les interactions avec ce profil sont désactivées.'),
              trailing: TextButton(
                onPressed: _blockLoading ? null : _toggleBlockProfile,
                child: const Text('Débloquer'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 36),
        Row(
          children: [
            Expanded(
              child: Text(
                'Compétences',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge,
              ),
            ),
            if (_isOwnProfile)
              TextButton.icon(
                onPressed: _openSkills,
                icon: const Icon(
                  Icons.edit_outlined,
                ),
                label: const Text('Gérer'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        _buildSkillsSection(),
        const SizedBox(height: 36),
        Text(
          'Projets',
          style: Theme.of(context)
              .textTheme
              .titleLarge,
        ),
        const SizedBox(height: 12),
        _buildProjectsSection(),
      ],
    );
  }

  Widget _buildSkillsSection() {
    if (_skillsLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    if (_skills.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.psychology_outlined,
                size: 40,
                color: Theme.of(context)
                    .colorScheme
                    .primary,
              ),
              const SizedBox(height: 10),
              Text(
                _isOwnProfile
                    ? 'Aucune compétence ajoutée.'
                    : 'Aucune compétence renseignée.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium,
              ),
              if (_isOwnProfile) ...[
                const SizedBox(height: 6),
                const Text(
                  'Ajoute tes compétences pour améliorer '
                  'tes recommandations TCHAKA.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _openSkills,
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'Ajouter une compétence',
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16,
        ),
        child: Column(
          children:
              _skills.map(_buildSkillRow).toList(),
        ),
      ),
    );
  }
    Widget _buildSkillRow(
    Map<String, dynamic> skill,
  ) {
    final name = _skillName(skill);
    final category =
        _skillCategory(skill);
    final proficiency =
        _skillProficiency(skill);

    return Padding(
      padding:
          const EdgeInsets.symmetric(
        vertical: 8,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            child: Text(
              name.isNotEmpty
                  ? name[0].toUpperCase()
                  : '?',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium,
                ),
                if (category != null)
                  Text(
                    category,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize:
                MainAxisSize.min,
            children: List.generate(
              5,
              (index) => Icon(
                index < proficiency
                    ? Icons.star
                    : Icons.star_border,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectsSection() {
    if (_projectsLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    if (_projects.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.rocket_launch_outlined,
                size: 42,
                color: Theme.of(context)
                    .colorScheme
                    .primary,
              ),
              const SizedBox(height: 12),
              Text(
                'Aucun projet publié.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                _isOwnProfile
                    ? 'Tes projets publiés apparaîtront ici.'
                    : 'Les projets publics de cet utilisateur '
                      'apparaîtront ici.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children:
          _projects.map(_buildProjectCard).toList(),
    );
  }

  Widget _buildProjectCard(
    Map<String, dynamic> project,
  ) {
    final title =
        project['title']?.toString() ??
            'Projet sans titre';

    final description =
        project['description']?.toString();

    final category =
        project['category']?.toString();

    final coverImageUrl =
        project['cover_image_url']?.toString();

    final projectId =
        project['id']?.toString();

    return Card(
      margin:
          const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: projectId == null ||
                projectId.trim().isEmpty
            ? null
            : () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ProjectDetailScreen(
                      projectId: projectId,
                    ),
                  ),
                );
              },
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            if (coverImageUrl != null &&
                coverImageUrl.trim().isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 8,
                child: Image.network(
                  coverImageUrl,
                  fit: BoxFit.cover,
                  errorBuilder:
                      (context, error, stackTrace) {
                    return Container(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: const Center(
                        child: Icon(
                          Icons
                              .image_not_supported_outlined,
                          size: 36,
                        ),
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding:
                  const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium,
                  ),
                  if (category != null &&
                      category.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Chip(
                      label: Text(category),
                      visualDensity:
                          VisualDensity.compact,
                    ),
                  ],
                  if (description != null &&
                      description.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      description,
                      maxLines: 3,
                      overflow:
                          TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.public,
                        size: 18,
                        color: Theme.of(context)
                            .colorScheme
                            .primary,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Projet public',
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.chevron_right,
                      ),
                    ],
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

class _StatCounter extends StatelessWidget {
  const _StatCounter({
    required this.count,
    required this.label,
    required this.onTap,
  });

  final int count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
