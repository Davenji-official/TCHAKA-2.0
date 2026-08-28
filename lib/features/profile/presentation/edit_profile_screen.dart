import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/profile_service.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _avatarUrlController = TextEditingController();
  final _bioController = TextEditingController();
  final _countryController = TextEditingController();
  final _cityController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _uploadingAvatar = false;
  String _mapVisibility = 'hidden';
  bool _locating = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _fullNameController.dispose();
    _avatarUrlController.dispose();
    _bioController.dispose();
    _countryController.dispose();
    _cityController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await ProfileService.getCurrentProfile();

      if (!mounted) return;

      if (profile != null) {
        _usernameController.text = profile['username'] as String? ?? '';
        _fullNameController.text = profile['full_name'] as String? ?? '';
        _avatarUrlController.text = profile['avatar_url'] as String? ?? '';
        _bioController.text = profile['bio'] as String? ?? '';
        _countryController.text = profile['country'] as String? ?? '';
        _cityController.text = profile['city'] as String? ?? '';
        _mapVisibility = profile['map_visibility'] as String? ?? 'hidden';
        _latitudeController.text = (profile['map_latitude'] as num?)?.toString() ?? '';
        _longitudeController.text = (profile['map_longitude'] as num?)?.toString() ?? '';
      }

      setState(() {
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = 'Impossible de charger ton profil.';
      });
    }
  }

  Future<void> _showAvatarPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir depuis la galerie'),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    final XFile? picked;

    try {
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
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

    setState(() {
      _uploadingAvatar = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;

      if (user == null) {
        throw const AuthException('Utilisateur non authentifié.');
      }

      final bytes = await picked.readAsBytes();
      final path = '${user.id}/avatar.jpg';

      await Supabase.instance.client.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      final publicUrl = Supabase.instance.client.storage
          .from('avatars')
          .getPublicUrl(path);

      if (!mounted) return;

      setState(() {
        // Cache-bust: the filename never changes, so without this the
        // app (and other people's cached copies) would keep showing
        // the old photo after a re-upload.
        _avatarUrlController.text =
            '$publicUrl?t=${DateTime.now().millisecondsSinceEpoch}';
        _uploadingAvatar = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _uploadingAvatar = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de téléverser la photo.'),
        ),
      );
    }
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const FormatException('Active les services de localisation.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const FormatException('Autorisation de localisation refusée.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latitudeController.text = position.latitude.toStringAsFixed(6);
        _longitudeController.text = position.longitude.toStringAsFixed(6);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is FormatException ? error.message : 'Impossible de récupérer ta position.')),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });

    try {
      await ProfileService.updateProfile(
        username: _usernameController.text,
        fullName: _fullNameController.text,
        avatarUrl: _avatarUrlController.text,
        bio: _bioController.text,
        country: _countryController.text,
        city: _cityController.text,
        mapVisibility: _mapVisibility,
        mapLatitude: double.tryParse(_latitudeController.text.trim()),
        mapLongitude: double.tryParse(_longitudeController.text.trim()),
      );

      if (!mounted) return;

      setState(() {
        _success = 'Profil mis à jour.';
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Impossible de sauvegarder ton profil.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Modifier mon profil'),
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final avatarUrl = _avatarUrlController.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Modifier mon profil'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 52,
                      backgroundImage: avatarUrl.isNotEmpty
                          ? NetworkImage(avatarUrl)
                          : null,
                      child: avatarUrl.isEmpty
                          ? Icon(
                              Icons.person_outline,
                              size: 48,
                              color: Theme.of(context).colorScheme.onSurface,
                            )
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Material(
                        color: Theme.of(context).colorScheme.primary,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _uploadingAvatar ? null : _showAvatarPicker,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: _uploadingAvatar
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onPrimary,
                                    ),
                                  )
                                : Icon(
                                    Icons.camera_alt_rounded,
                                    size: 18,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              TextFormField(
                controller: _fullNameController,
                textInputAction: TextInputAction.next,
                decoration: _decoration('Nom complet'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _usernameController,
                textInputAction: TextInputAction.next,
                decoration: _decoration('Nom d’utilisateur'),
                validator: (value) {
                  final username = value?.trim() ?? '';

                  if (username.isEmpty) {
                    return null;
                  }

                  if (username.length < 3) {
                    return 'Minimum 3 caractères.';
                  }

                  if (username.length > 30) {
                    return 'Maximum 30 caractères.';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _bioController,
                maxLines: 4,
                maxLength: 160,
                decoration: _decoration('Bio'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _countryController,
                textInputAction: TextInputAction.next,
                decoration: _decoration('Pays'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _cityController,
                textInputAction: TextInputAction.done,
                decoration: _decoration('Ville'),
              ),
              const SizedBox(height: 20),
              Text('TCHAKA Maps', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('Choisis si tu veux apparaître sur la carte. Ta position exacte n’est jamais affichée si tu choisis « Approximative ».', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _mapVisibility,
                decoration: _decoration('Visibilité sur Maps'),
                items: const [
                  DropdownMenuItem(value: 'hidden', child: Text('Ne pas apparaître')),
                  DropdownMenuItem(value: 'approximate', child: Text('Position approximative')),
                  DropdownMenuItem(value: 'public', child: Text('Position publique')),
                ],
                onChanged: (value) { if (value != null) setState(() => _mapVisibility = value); },
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextFormField(controller: _latitudeController, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: _decoration('Latitude'))),
                const SizedBox(width: 12),
                Expanded(child: TextFormField(controller: _longitudeController, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: _decoration('Longitude'))),
              ]),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded),
                label: const Text('Utiliser ma position actuelle'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              if (_success != null) ...[
                const SizedBox(height: 16),
                Text(
                  _success!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _saveProfile,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Sauvegarder'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
