import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../theme/app_theme.dart';
import '../../safety/data/safety_service.dart';
import '../../safety/presentation/admin_moderation_screen.dart';
import 'edit_profile_screen.dart';
import 'skills_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _signingOut = false;
  bool _loadingPrefs = true;
  bool _admin = false;
  String _privacy = 'public';
  final Map<String, bool> _notifications = {
    'likes': true,
    'comments': true,
    'follows': true,
    'messages': true,
    'projects': true,
    'system': true,
  };

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final data = await SafetyService.getPrivacy();
      final prefsRaw = data['notification_preferences'];
      final prefs = prefsRaw is Map ? Map<String, dynamic>.from(prefsRaw) : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _privacy = '${data['privacy_level'] ?? 'public'}';
        for (final key in _notifications.keys) {
          _notifications[key] = prefs[key] is bool ? prefs[key] as bool : true;
        }
      });
      try {
        final admin = await Supabase.instance.client.rpc('is_admin');
        if (mounted) setState(() => _admin = admin == true);
      } catch (_) {}
    } catch (_) {
      // Defaults remain usable.
    } finally {
      if (mounted) setState(() => _loadingPrefs = false);
    }
  }

  Future<void> _setPrivacy(String value) async {
    final old = _privacy;
    setState(() => _privacy = value);
    try {
      await SafetyService.setPrivacy(value);
    } catch (e) {
      if (!mounted) return;
      setState(() => _privacy = old);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Impossible de modifier la confidentialité : $e')));
    }
  }

  Future<void> _setNotification(String key, bool value) async {
    setState(() => _notifications[key] = value);
    try {
      await SafetyService.setNotificationPreference(key, value);
    } catch (e) {
      if (!mounted) return;
      setState(() => _notifications[key] = !value);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Impossible de modifier ce réglage : $e')));
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer définitivement le compte ?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Cette action est irréversible. Tes données liées au compte seront supprimées selon les règles de cascade de TCHAKA.'),
          const SizedBox(height: 16),
          TextField(controller: controller, decoration: const InputDecoration(labelText: 'Tape SUPPRIMER pour confirmer')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TchakaTheme.danger),
            onPressed: () => Navigator.pop(context, controller.text.trim().toUpperCase() == 'SUPPRIMER'),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true || !mounted) return;

    try {
      await SafetyService.deleteAccount();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Suppression impossible : $e')));
    }
  }

  void _showPrivacy() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Confidentialité', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('Choisis ce que les autres peuvent voir de ton profil.'),
            const SizedBox(height: 16),
            RadioListTile<String>(value: 'public', groupValue: _privacy, title: const Text('Public'), subtitle: const Text('Profil visible dans la découverte.'), onChanged: _loadingPrefs ? null : (v) { if (v != null) { Navigator.pop(context); _setPrivacy(v); } }),
            RadioListTile<String>(value: 'limited', groupValue: _privacy, title: const Text('Limité'), subtitle: const Text('Identité de base visible, détails personnels réduits.'), onChanged: _loadingPrefs ? null : (v) { if (v != null) { Navigator.pop(context); _setPrivacy(v); } }),
            RadioListTile<String>(value: 'private', groupValue: _privacy, title: const Text('Privé'), subtitle: const Text('Profil retiré de la découverte pour les autres.'), onChanged: _loadingPrefs ? null : (v) { if (v != null) { Navigator.pop(context); _setPrivacy(v); } }),
          ]),
        ),
      ),
    );
  }

  void _showNotifications() {
    final labels = <String, String>{
      'likes': 'J’aime',
      'comments': 'Commentaires',
      'follows': 'Abonnements',
      'messages': 'Messages',
      'projects': 'Projets et collaborations',
      'system': 'Système et sécurité',
    };
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(builder: (context, setSheetState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: ListView(shrinkWrap: true, children: [
            Text('Notifications', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('Contrôle les notifications que TCHAKA peut générer pour ton compte.'),
            const SizedBox(height: 12),
            for (final entry in labels.entries)
              SwitchListTile(
                value: _notifications[entry.key] ?? true,
                title: Text(entry.value),
                onChanged: (value) async {
                  setSheetState(() => _notifications[entry.key] = value);
                  await _setNotification(entry.key, value);
                },
              ),
          ]),
        ),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = Supabase.instance.client.auth.currentUser?.email;
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          if (email != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Connecté avec', style: Theme.of(context).textTheme.labelMedium), const SizedBox(height: 2), Text(email, style: Theme.of(context).textTheme.titleMedium)])),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.person_outline), title: const Text('Modifier le profil'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditProfileScreen()))),
          ListTile(leading: const Icon(Icons.workspace_premium_outlined), title: const Text('Compétences'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SkillsScreen()))),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.notifications_outlined), title: const Text('Notifications'), subtitle: Text(_loadingPrefs ? 'Chargement…' : 'Préférences personnalisables'), trailing: const Icon(Icons.chevron_right_rounded), onTap: _loadingPrefs ? null : _showNotifications),
          ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Confidentialité'), subtitle: Text(_loadingPrefs ? 'Chargement…' : _privacyLabel), trailing: const Icon(Icons.chevron_right_rounded), onTap: _loadingPrefs ? null : _showPrivacy),
          if (_admin) ...[
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.admin_panel_settings_outlined), title: const Text('Modération'), subtitle: const Text('File des signalements'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminModerationScreen()))),
          ],
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.description_outlined), title: const Text('Conditions d’utilisation'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => _showLegal('Conditions d’utilisation', 'TCHAKA permet de créer, découvrir et développer des projets. Tu restes responsable des contenus que tu publies. Les abus, fraudes, harcèlement, usurpations et contenus illégaux peuvent entraîner la suppression du contenu ou du compte.')),
          ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: const Text('Politique de confidentialité'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => _showLegal('Politique de confidentialité', 'TCHAKA traite les données nécessaires au fonctionnement du compte, à la découverte, à la collaboration, à la sécurité, à la modération et aux notifications. Les paramètres de confidentialité permettent de contrôler la visibilité du profil. Une version juridique complète doit être publiée avant la mise sur le marché.')),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.logout_rounded, color: TchakaTheme.danger), title: const Text('Se déconnecter', style: TextStyle(color: TchakaTheme.danger)), onTap: _signingOut ? null : _signOut),
          ListTile(leading: const Icon(Icons.delete_forever_outlined, color: TchakaTheme.danger), title: const Text('Supprimer mon compte', style: TextStyle(color: TchakaTheme.danger)), onTap: _deleteAccount),
          const SizedBox(height: 36),
          Center(child: Column(children: [Text('TCHAKA', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2)), const SizedBox(height: 4), Text('propulsé par FIBRAXA', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: TchakaTheme.textMuted))])),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  String get _privacyLabel => switch (_privacy) { 'limited' => 'Limité', 'private' => 'Privé', _ => 'Public' };

  void _showLegal(String title, String text) {
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (context) => DraggableScrollableSheet(initialChildSize: .72, expand: false, builder: (context, controller) => Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)), const SizedBox(height: 14), Expanded(child: SingleChildScrollView(controller: controller, child: Text(text, style: Theme.of(context).textTheme.bodyLarge)))]))));
  }
}
