import 'dart:math' as math;

import '../../../restaurants/domain/entities/restaurant.dart';

/// What the map draws at a given zoom.
enum MapStage {
  /// Whole city: numbered dots only.
  city,

  /// District: numbered dots for busy spots, simple pins for the rest.
  area,

  /// Streets: photo markers with ratings.
  street;

  static MapStage forZoom(double zoom) {
    if (zoom < 13) return MapStage.city;
    if (zoom < 15.5) return MapStage.area;
    return MapStage.street;
  }

  /// Markers closer than this (in logical pixels) are grouped.
  double get groupingDistance => switch (this) {
        MapStage.city => 84,
        MapStage.area => 56,
        MapStage.street => 64,
      };
}

/// A latitude/longitude box. [west] is greater than [east] when the box
/// crosses the 180° meridian.
class MapArea {
  const MapArea({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  double get _width => west <= east ? east - west : east - west + 360;

  bool contains(double latitude, double longitude) {
    if (latitude < south || latitude > north) return false;
    return west <= east
        ? longitude >= west && longitude <= east
        : longitude >= west || longitude <= east;
  }

  bool containsArea(MapArea other) {
    if (other.south < south || other.north > north) return false;
    if (_width >= 360) return true;
    return other._width <= _width &&
        contains(other.south, other.west) &&
        contains(other.north, other.east);
  }

  /// Grows the box on every side by [fraction] of its size.
  MapArea expanded(double fraction) {
    final dLat = (north - south) * fraction;
    final dLng = _width * fraction;
    final wide = _width + 2 * dLng >= 360;
    return MapArea(
      south: math.max(-90, south - dLat),
      north: math.min(90, north + dLat),
      west: wide ? -180 : _wrap(west - dLng),
      east: wide ? 180 : _wrap(east + dLng),
    );
  }

  static double _wrap(double longitude) {
    if (longitude < -180) return longitude + 360;
    if (longitude > 180) return longitude - 360;
    return longitude;
  }
}

/// One marker on the map: a single restaurant or a group of them.
class MapCluster {
  const MapCluster({
    required this.restaurants,
    required this.latitude,
    required this.longitude,
  });

  final List<Restaurant> restaurants;
  final double latitude;
  final double longitude;

  int get count => restaurants.length;
  bool get isSingle => restaurants.length == 1;
}

/// Groups restaurants by how close they appear on screen, so it behaves the
/// same in every city without any list of districts.
abstract final class MapClusterer {
  /// Zoom used when a group can no longer be split by zooming in.
  static const maxZoom = 19.0;

  /// Positions depend only on [zoom], never on the visible area, so dots do
  /// not jump around while the map is dragged.
  static List<MapCluster> cluster(List<Restaurant> restaurants, double zoom) {
    final distance = MapStage.forZoom(zoom).groupingDistance;
    final scale = 256 * math.pow(2, zoom).toDouble();

    var groups = [
      for (final r in restaurants)
        if (r.hasLocation) _Group.of(r, scale),
    ]..sort((a, b) => a.members.first.id.compareTo(b.members.first.id));

    // Group centres move as groups grow, so repeat until none overlap.
    for (var pass = 0; pass < 8; pass++) {
      final merged = _merge(groups, distance);
      if (merged.length == groups.length) break;
      groups = merged;
    }
    return [for (final g in groups) g.toCluster(scale)];
  }

  static List<_Group> _merge(List<_Group> groups, double distance) {
    // A grid keeps this fast: only neighbouring cells can hold a match.
    final cells = <(int, int), List<_Group>>{};
    final result = <_Group>[];
    for (final group in groups) {
      final cx = (group.x / distance).floor();
      final cy = (group.y / distance).floor();
      _Group? nearest;
      var best = distance * distance;
      for (var i = cx - 1; i <= cx + 1; i++) {
        for (var j = cy - 1; j <= cy + 1; j++) {
          for (final other in cells[(i, j)] ?? const <_Group>[]) {
            final dx = other.x - group.x;
            final dy = other.y - group.y;
            final d = dx * dx + dy * dy;
            if (d < best) {
              best = d;
              nearest = other;
            }
          }
        }
      }
      if (nearest != null) {
        nearest.pending.add(group);
      } else {
        final seed = group.copy();
        result.add(seed);
        (cells[(cx, cy)] ??= []).add(seed);
      }
    }
    for (final group in result) {
      group.absorbPending();
    }
    return result;
  }

  /// The first zoom at which [cluster] breaks apart, or null when its
  /// restaurants share one spot (a food court, for example).
  static double? splitZoom(MapCluster cluster, double zoom) {
    for (var z = zoom.floorToDouble() + 1; z <= maxZoom; z++) {
      if (MapClusterer.cluster(cluster.restaurants, z).length > 1) return z;
    }
    return null;
  }
}

class _Group {
  _Group(this.members, this.x, this.y);

  factory _Group.of(Restaurant r, double scale) {
    final sin = math
        .sin(r.latitude! * math.pi / 180)
        .clamp(-0.9999, 0.9999)
        .toDouble();
    return _Group(
      [r],
      (r.longitude! + 180) / 360 * scale,
      (0.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * scale,
    );
  }

  final List<Restaurant> members;
  final List<_Group> pending = [];
  double x;
  double y;

  _Group copy() => _Group([...members], x, y);

  void absorbPending() {
    for (final other in pending) {
      final total = members.length + other.members.length;
      x = (x * members.length + other.x * other.members.length) / total;
      y = (y * members.length + other.y * other.members.length) / total;
      members.addAll(other.members);
    }
    pending.clear();
  }

  MapCluster toCluster(double scale) {
    if (members.length == 1) {
      return MapCluster(
        restaurants: members,
        latitude: members.first.latitude!,
        longitude: members.first.longitude!,
      );
    }
    final n = math.pi * (1 - 2 * y / scale);
    final latitude =
        math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
    return MapCluster(
      restaurants: members,
      latitude: latitude,
      longitude: x / scale * 360 - 180,
    );
  }
}
