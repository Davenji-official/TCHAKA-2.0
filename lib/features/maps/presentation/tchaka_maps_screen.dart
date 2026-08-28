import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';

class TchakaMapsScreen extends StatefulWidget {
  const TchakaMapsScreen({super.key});

  @override
  State<TchakaMapsScreen> createState() => _TchakaMapsScreenState();
}

class _TchakaMapsScreenState extends State<TchakaMapsScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  String _filter = 'all';
  bool _loading = true;
  bool _locating = false;
  String? _error;
  LatLng _center = const LatLng(18.5944, -72.3074);
  double _zoom = 11.0;
  List<_MapItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response = await Supabase.instance.client.rpc(
        'map_discovery',
        params: {
          'p_type': _filter,
          'p_query': _searchController.text.trim(),
          'p_limit': 200,
        },
      );

      final rows = (response as List)
          .map((row) => _MapItem.fromMap(Map<String, dynamic>.from(row as Map)))
          .where((item) => item.position != null)
          .toList(growable: false);

      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });

      if (rows.isNotEmpty) {
        final first = rows.first.position!;
        _center = first;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          try {
            _mapController.move(first, _zoom);
          } catch (_) {
            // The map may not be attached yet; the initial camera remains valid.
          }
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger TCHAKA Maps.';
      });
    }
  }

  Future<void> _goToMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) throw const _LocationException('Active les services de localisation.');

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const _LocationException('Autorisation de localisation refusée.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final point = LatLng(position.latitude, position.longitude);
      _mapController.move(point, 14);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is _LocationException ? error.message : 'Localisation indisponible.')),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _openItem(_MapItem item) {
    if (item.type == 'project') {
      context.push('/projects/${item.id}');
    } else {
      context.push('/profile/${item.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('TCHAKA Maps'),
        actions: [
          IconButton(
            tooltip: 'Ma position',
            onPressed: _locating ? null : _goToMyLocation,
            icon: _locating
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _zoom,
              onPositionChanged: (position, _) {
                _center = position.center;
                _zoom = position.zoom;
              },
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
            ),
            children: [
              TileLayer(
                urlTemplate: const String.fromEnvironment(
                  'TCHAKA_MAP_TILE_URL',
                  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                userAgentPackageName: 'com.tchaka.app',
              ),
              MarkerLayer(
                markers: _items.map((item) {
                  final position = item.position!;
                  return Marker(
                    point: position,
                    width: 52,
                    height: 52,
                    child: GestureDetector(
                      onTap: () => _openItem(item),
                      child: Tooltip(
                        message: item.title,
                        child: Container(
                          decoration: BoxDecoration(
                            color: item.type == 'project' ? theme.colorScheme.primary : theme.colorScheme.secondary,
                            shape: BoxShape.circle,
                            border: Border.all(color: theme.colorScheme.surface, width: 3),
                            boxShadow: const [BoxShadow(blurRadius: 8, offset: Offset(0, 3))],
                          ),
                          child: Icon(
                            item.type == 'project' ? Icons.rocket_launch_rounded : Icons.person_rounded,
                            color: theme.colorScheme.onPrimary,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 5,
                  borderRadius: BorderRadius.circular(18),
                  child: TextField(
                    controller: _searchController,
                    onSubmitted: (_) => _loadItems(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Rechercher un projet ou un talent',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: IconButton(
                        onPressed: _loadItems,
                        icon: const Icon(Icons.arrow_forward_rounded),
                      ),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip('all', 'Tout', Icons.public_rounded),
                        _filterChip('projects', 'Projets', Icons.rocket_launch_rounded),
                        _filterChip('people', 'Talents', Icons.people_alt_rounded),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const Positioned(
              top: 122,
              right: 16,
              child: Card(child: Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))),
            ),
          if (_error != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_error!)),
                      TextButton(onPressed: _loadItems, child: const Text('Réessayer')),
                    ],
                  ),
                ),
              ),
            ),
          if (!_loading && _items.isEmpty && _error == null)
            const Positioned(
              left: 24,
              right: 24,
              bottom: 24,
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Aucun projet ou talent visible sur cette carte pour le moment.'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip(String value, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: _filter == value,
        avatar: Icon(icon, size: 17),
        label: Text(label),
        onSelected: (_) {
          setState(() => _filter = value);
          _loadItems();
        },
      ),
    );
  }
}

class _MapItem {
  const _MapItem({required this.type, required this.id, required this.title, required this.position});

  final String type;
  final String id;
  final String title;
  final LatLng? position;

  factory _MapItem.fromMap(Map<String, dynamic> map) {
    final lat = (map['latitude'] as num?)?.toDouble();
    final lng = (map['longitude'] as num?)?.toDouble();
    final position = lat != null && lng != null ? LatLng(lat, lng) : null;
    return _MapItem(
      type: map['result_type'] as String? ?? 'project',
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'TCHAKA',
      position: position,
    );
  }
}

class _LocationException implements Exception {
  const _LocationException(this.message);
  final String message;
}
