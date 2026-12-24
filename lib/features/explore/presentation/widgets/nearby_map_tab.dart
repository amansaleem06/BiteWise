import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/services/location_service.dart';
import '../../../connect/presentation/providers/connect_providers.dart';
import '../../../connect/presentation/widgets/connect_sheet.dart';
import '../../../restaurants/domain/entities/restaurant.dart';
import '../../../restaurants/presentation/widgets/claim_status_badge.dart';
import '../../domain/services/map_clusterer.dart';
import '../providers/explore_providers.dart';
import 'clean_map_style.dart';
import 'map_markers.dart';

/// Viewer position + nearby restaurants, loaded together.
class NearbyState {
  const NearbyState({required this.position, required this.restaurants});

  final Position? position;
  final List<Restaurant> restaurants;
}

/// Used when GPS is denied or times out so the map still renders.
const _fallbackMapCenter = LatLng(47.4979, 19.0402);

/// The viewer's position, or null when location is off or denied.
final viewerPositionProvider = FutureProvider.autoDispose<Position?>(
  (ref) => LocationService().currentPosition(),
);

final nearbyProvider = FutureProvider.autoDispose<NearbyState>((ref) async {
  final position = await ref.watch(viewerPositionProvider.future);
  final latitude = position?.latitude ?? _fallbackMapCenter.latitude;
  final longitude = position?.longitude ?? _fallbackMapCenter.longitude;
  final restaurants =
      await ref.read(exploreRepositoryProvider).fetchNearbyRestaurants(
            latitude: latitude,
            longitude: longitude,
          );
  return NearbyState(position: position, restaurants: restaurants);
});

/// Clean map of restaurants: numbered dots for a city, simple pins for a
/// district, photos with ratings for a street.
///
/// [isActive] must be true only when the map tab is visible so the map
/// platform view is not kept alive under other Explore tabs / main tabs.
class NearbyMapTab extends ConsumerStatefulWidget {
  const NearbyMapTab({super.key, this.isActive = true});

  final bool isActive;

  @override
  ConsumerState<NearbyMapTab> createState() => _NearbyMapTabState();
}

class _NearbyMapTabState extends ConsumerState<NearbyMapTab> {
  static const _cityZoom = 12.0;
  static const _viewerZoom = 14.0;

  /// Photos are only fetched for this many markers per view.
  static const _maxPhotos = 24;

  GoogleMapController? _controller;
  CameraPosition _camera =
      const CameraPosition(target: _fallbackMapCenter, zoom: _cityZoom);
  bool _positionHandled = false;

  final _restaurants = <String, Restaurant>{};
  MapArea? _visible;
  MapArea? _loaded;
  bool _loading = false;
  bool _loadFailed = false;
  bool _complete = true;
  int _loadId = 0;

  Restaurant? _selected;
  Set<Marker> _markers = {};
  int _drawId = 0;

  final _photos = <String, Future<ui.Image?>>{};
  final _photoIcons = <String, BitmapDescriptor>{};

  MapStage get _stage => MapStage.forZoom(_camera.zoom);

  @override
  void didUpdateWidget(NearbyMapTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      // The platform map is gone; refresh its data the next time it opens.
      _controller = null;
      _loaded = null;
      _loadId++;
      _loading = false;
      _selected = null;
    }
  }

  @override
  void dispose() {
    for (final photo in _photos.values) {
      unawaited(photo.then((image) => image?.dispose()));
    }
    super.dispose();
  }

  // ---------- Camera ----------

  void _handlePosition(Position? position) {
    if (_positionHandled || _controller == null) return;
    _positionHandled = true;
    if (position == null) {
      unawaited(_onCameraIdle());
    } else {
      _moveTo(LatLng(position.latitude, position.longitude), _viewerZoom);
    }
  }

  void _moveTo(LatLng target, double zoom) {
    final controller = _controller;
    if (controller == null) return;
    // A hair past the step, because phones can settle at 13.9999.
    unawaited(
      controller.animateCamera(CameraUpdate.newLatLngZoom(target, zoom + 0.02)),
    );
  }

  void _onCameraMove(CameraPosition camera) {
    final before = _camera;
    _camera = camera;
    final stageChanged = _stage != MapStage.forZoom(before.zoom);
    if (stageChanged) setState(() {});
    if (stageChanged || before.zoom.floor() != camera.zoom.floor()) {
      unawaited(_draw());
    }
  }

  Future<void> _onCameraIdle() async {
    final controller = _controller;
    // Wait for the first location answer, so opening the map does not load
    // the default city and then the viewer's own.
    if (controller == null || !_positionHandled) return;
    final bounds = await controller.getVisibleRegion();
    if (!mounted || _controller != controller) return;
    final visible = MapArea(
      south: bounds.southwest.latitude,
      west: bounds.southwest.longitude,
      north: bounds.northeast.latitude,
      east: bounds.northeast.longitude,
    );
    _visible = visible;
    unawaited(_draw());
    if (_loaded?.containsArea(visible) ?? false) return;
    await _load(visible.expanded(0.5));
  }

  // ---------- Data ----------

  Future<void> _load(MapArea area) async {
    final id = ++_loadId;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final result = await ref
          .read(exploreRepositoryProvider)
          .fetchRestaurantsInArea(area);
      if (!mounted || id != _loadId) return;
      setState(() {
        _loading = false;
        _complete = result.complete;
        // An incomplete area is loaded again once the viewer zooms in.
        _loaded = result.complete ? area : null;
        if (result.complete) {
          _restaurants.removeWhere(
            (_, r) => area.contains(r.latitude!, r.longitude!),
          );
        }
        for (final r in result.restaurants) {
          _restaurants[r.id] = r;
        }
      });
      unawaited(_draw());
    } catch (e) {
      debugPrint('Map restaurants failed to load: $e');
      if (!mounted || id != _loadId) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  void _retry() {
    final visible = _visible;
    if (visible != null) unawaited(_load(visible.expanded(0.5)));
  }

  Future<ui.Image?> _photo(Restaurant restaurant) =>
      _photos[restaurant.id] ??= _loadPhoto(restaurant);

  Future<ui.Image?> _loadPhoto(Restaurant restaurant) async {
    try {
      final own = restaurant.coverUrl ?? restaurant.logoUrl;
      final url = own != null && own.isNotEmpty
          ? own
          : await ref
              .read(exploreRepositoryProvider)
              .fetchMapPhotoUrl(restaurant);
      if (url == null) return null;
      return await _resolve(
        ResizeImage(CachedNetworkImageProvider(url), width: 200),
      );
    } catch (e) {
      debugPrint('Map photo failed for ${restaurant.id}: $e');
      return null;
    }
  }

  static Future<ui.Image?> _resolve(ImageProvider provider) {
    final done = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image.clone());
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (_, __) {
        if (!done.isCompleted) done.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  // ---------- Markers ----------

  Future<void> _draw() async {
    final visible = _visible;
    if (!mounted || visible == null) return;
    final id = ++_drawId;
    final stage = _stage;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    // Whole zoom steps keep dots steady while the viewer pinches slightly.
    final zoom = _camera.zoom.floorToDouble();
    final clusterZoom = MapStage.forZoom(zoom) == stage ? zoom : _camera.zoom;
    final onScreen = visible.expanded(0.3);
    final clusters =
        MapClusterer.cluster(_restaurants.values.toList(), clusterZoom)
            .where((c) => onScreen.contains(c.latitude, c.longitude))
            .toList();

    final markers = <Marker>{};
    final missing = <Restaurant>[];
    for (final cluster in clusters) {
      if (stage == MapStage.city || !cluster.isSingle) {
        markers.add(await _dotMarker(cluster, ratio));
        continue;
      }
      final restaurant = cluster.restaurants.single;
      final selected = restaurant.id == _selected?.id;
      final BitmapDescriptor icon;
      if (stage == MapStage.area) {
        icon = await MapMarkers.pin(ratio, selected: selected);
      } else {
        final ready = _photoIcons[_iconKey(restaurant, selected)];
        if (ready == null) missing.add(restaurant);
        icon = ready ??
            await MapMarkers.photo(
              pixelRatio: ratio,
              rating: restaurant.averageRating,
              selected: selected,
            );
      }
      markers.add(_restaurantMarker(restaurant, icon, selected: selected));
    }
    if (!mounted || id != _drawId) return;
    setState(() => _markers = markers);

    // Photos arrive one by one and replace the placeholder.
    await Future.wait([
      for (final restaurant in missing.take(_maxPhotos))
        _addPhoto(restaurant, id, ratio),
    ]);
  }

  static String _iconKey(Restaurant r, bool selected) =>
      '${r.id}:${r.averageRating?.toStringAsFixed(1)}:$selected';

  Future<void> _addPhoto(
      Restaurant restaurant, int drawId, double ratio) async {
    final image = await _photo(restaurant);
    if (!mounted) return;
    final selected = restaurant.id == _selected?.id;
    final icon = await MapMarkers.photo(
      pixelRatio: ratio,
      image: image,
      rating: restaurant.averageRating,
      selected: selected,
    );
    _photoIcons[_iconKey(restaurant, selected)] = icon;
    if (!mounted || drawId != _drawId || image == null) return;
    final marker = _restaurantMarker(restaurant, icon, selected: selected);
    setState(() {
      _markers = {
        for (final m in _markers)
          if (m.markerId != marker.markerId) m,
        marker,
      };
    });
  }

  Future<Marker> _dotMarker(MapCluster cluster, double ratio) async => Marker(
        markerId: MarkerId(
          'dot:${cluster.restaurants.first.id}:${cluster.count}',
        ),
        position: LatLng(cluster.latitude, cluster.longitude),
        icon: await MapMarkers.dot(cluster.count, ratio),
        anchor: const Offset(0.5, 0.5),
        consumeTapEvents: true,
        onTap: () => _openCluster(cluster),
      );

  Marker _restaurantMarker(
    Restaurant restaurant,
    BitmapDescriptor icon, {
    required bool selected,
  }) =>
      Marker(
        markerId: MarkerId(restaurant.id),
        position: LatLng(restaurant.latitude!, restaurant.longitude!),
        icon: icon,
        consumeTapEvents: true,
        zIndexInt: selected ? 2 : 1,
        onTap: () => _select(restaurant),
      );

  void _select(Restaurant? restaurant) {
    if (_selected?.id == restaurant?.id) return;
    setState(() => _selected = restaurant);
    unawaited(_draw());
    final controller = _controller;
    if (restaurant == null || controller == null) return;
    // Centre it, so the preview card never covers the marker.
    unawaited(
      controller.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(restaurant.latitude!, restaurant.longitude!),
        ),
      ),
    );
  }

  void _openCluster(MapCluster cluster) {
    _select(null);
    final target = LatLng(cluster.latitude, cluster.longitude);
    if (cluster.isSingle) {
      _moveTo(target, _viewerZoom);
      return;
    }
    final zoom = MapClusterer.splitZoom(cluster, _camera.zoom);
    if (zoom != null) {
      _moveTo(target, zoom);
    } else {
      unawaited(_showSharedSpot(cluster.restaurants));
    }
  }

  /// Restaurants at the same address cannot be split by zooming, so list them.
  Future<void> _showSharedSpot(List<Restaurant> restaurants) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final r in restaurants)
                ListTile(
                  leading: const Icon(Icons.restaurant_rounded),
                  title: Text(r.name),
                  subtitle: r.averageRating == null
                      ? null
                      : Text('${r.averageRating!.toStringAsFixed(1)} ★'),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    context.push(Routes.restaurantPath(r.id));
                  },
                ),
            ],
          ),
        ),
      );

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    if (!widget.isActive) return const SizedBox.shrink();

    final positionAsync = ref.watch(viewerPositionProvider);
    final position = positionAsync.valueOrNull;
    ref.listen(viewerPositionProvider, (_, next) {
      if (!next.isLoading) _handlePosition(next.valueOrNull);
    });

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: _camera,
          style: CleanMapStyle.json(Theme.of(context).brightness, _stage),
          onMapCreated: (controller) {
            _controller = controller;
            final current = ref.read(viewerPositionProvider);
            if (_positionHandled) {
              unawaited(_onCameraIdle());
            } else if (!current.isLoading) {
              _handlePosition(current.valueOrNull);
            }
          },
          onCameraMove: _onCameraMove,
          onCameraIdle: _onCameraIdle,
          minMaxZoomPreference:
              const MinMaxZoomPreference(3, MapClusterer.maxZoom),
          myLocationEnabled: position != null,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
          buildingsEnabled: false,
          indoorViewEnabled: false,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          padding: const EdgeInsets.only(bottom: 88),
          // Win the gesture arena against the parent TabBarView.
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            const Factory<EagerGestureRecognizer>(
              EagerGestureRecognizer.new,
            ),
          },
          onTap: (_) => _select(null),
          markers: _markers,
        ),
        Positioned(
          top: AppSpacing.sm,
          left: AppSpacing.md,
          right: AppSpacing.md,
          child: Center(child: _notice(positionAsync.isLoading, position)),
        ),
        Positioned(
          left: AppSpacing.md,
          right: AppSpacing.md,
          bottom: 96,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.small(
                heroTag: null,
                tooltip: 'My location',
                elevation: 2,
                backgroundColor: Theme.of(context).colorScheme.surface,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                shape: const CircleBorder(),
                onPressed: () {
                  if (position != null) {
                    _moveTo(
                      LatLng(position.latitude, position.longitude),
                      _viewerZoom,
                    );
                  } else {
                    _positionHandled = false;
                    ref.invalidate(viewerPositionProvider);
                  }
                },
                child: const Icon(Icons.near_me_outlined),
              ),
              if (_selected != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _RestaurantPreviewCard(
                  restaurant: _selected!,
                  viewer: position,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// One short message at a time, so the map itself stays clear.
  Widget _notice(bool locating, Position? position) {
    if (_loadFailed) {
      return _MapNotice(
        text: 'Couldn’t load restaurants.',
        action: 'Retry',
        onTap: _retry,
      );
    }
    if (locating || _loading) {
      return const _MapNotice(text: 'Finding restaurants…', busy: true);
    }
    if (!_complete) {
      return const _MapNotice(text: 'Zoom in to see every restaurant');
    }
    final visible = _visible;
    if (visible != null &&
        _loaded != null &&
        !_restaurants.values
            .any((r) => visible.contains(r.latitude!, r.longitude!))) {
      return const _MapNotice(text: 'No restaurants here yet');
    }
    if (position == null) {
      return const _MapNotice(text: 'Location is off');
    }
    return const SizedBox.shrink();
  }
}

class _MapNotice extends StatelessWidget {
  const _MapNotice({
    required this.text,
    this.busy = false,
    this.action,
    this.onTap,
  });

  final String text;
  final bool busy;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 1,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) ...[
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(child: Text(text, style: theme.textTheme.bodySmall)),
              if (action != null) ...[
                const SizedBox(width: AppSpacing.xs),
                Text(
                  action!,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RestaurantPreviewCard extends ConsumerWidget {
  const _RestaurantPreviewCard({required this.restaurant, this.viewer});

  final Restaurant restaurant;
  final Position? viewer;

  String get _details {
    final parts = [
      if (restaurant.cuisines.isNotEmpty) restaurant.cuisines.first,
      if (viewer != null)
        _distance(
          Geolocator.distanceBetween(
            viewer!.latitude,
            viewer!.longitude,
            restaurant.latitude!,
            restaurant.longitude!,
          ),
        )
      else if (restaurant.city != null)
        restaurant.city!,
    ];
    return parts.isEmpty ? 'View restaurant' : parts.join('  ·  ');
  }

  static String _distance(double metres) => metres < 1000
      ? '${(metres / 10).round() * 10} m'
      : '${(metres / 1000).toStringAsFixed(1)} km';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final rating = restaurant.averageRating;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => context.push(Routes.restaurantPath(restaurant.id)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: restaurant.logoUrl != null
                    ? CachedNetworkImageProvider(restaurant.logoUrl!)
                    : null,
                child: restaurant.logoUrl == null
                    ? const Icon(
                        Icons.storefront_outlined,
                        color: AppColors.primaryDark,
                      )
                    : null,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      restaurant.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    ClaimStatusBadge(restaurant: restaurant),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (rating != null) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: AppColors.ratingStar,
                          ),
                          Text(
                            ' ${rating.toStringAsFixed(1)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text('  ·  ', style: theme.textTheme.bodySmall),
                        ],
                        Flexible(
                          child: Text(
                            _details,
                            style: theme.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (ref.watch(canConnectProvider))
                IconButton(
                  tooltip: 'Connect with a friend',
                  icon: const Icon(Icons.group_add_outlined),
                  onPressed: () => ConnectSheet.show(
                    context,
                    restaurantId: restaurant.id,
                    restaurantName: restaurant.name,
                  ),
                ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
