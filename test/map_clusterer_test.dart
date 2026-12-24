import 'dart:convert';
import 'dart:math';

import 'package:bitewise/features/explore/domain/services/map_clusterer.dart';
import 'package:bitewise/features/explore/presentation/widgets/clean_map_style.dart';
import 'package:bitewise/features/restaurants/domain/entities/restaurant.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Restaurant _at(String id, double lat, double lng) =>
    Restaurant(id: id, name: id, latitude: lat, longitude: lng);

List<Restaurant> _scatter(double lat, double lng, int count, double spread) {
  final random = Random(7);
  return [
    for (var i = 0; i < count; i++)
      _at(
        '$lat-$i',
        lat + (random.nextDouble() - 0.5) * spread,
        lng + (random.nextDouble() - 0.5) * spread,
      ),
  ];
}

void main() {
  // Same rules everywhere: Budapest, Lahore, and Sydney.
  for (final (name, lat, lng) in [
    ('Budapest', 47.4979, 19.0402),
    ('Lahore', 31.5204, 74.3587),
    ('Sydney', -33.8688, 151.2093),
  ]) {
    test('$name: one dot zoomed out, separate places up close', () {
      final district = _scatter(lat, lng, 30, 0.01);
      final far = MapClusterer.cluster(district, 11);
      expect(far, hasLength(1));
      expect(far.single.count, 30);
      expect(far.single.latitude, closeTo(lat, 0.005));
      expect(far.single.longitude, closeTo(lng, 0.005));
      expect(MapClusterer.cluster(district, 18).length, greaterThan(20));
    });
  }

  test('every restaurant is counted exactly once and dots never overlap', () {
    final city = _scatter(47.5, 19.05, 500, 0.15);
    for (var zoom = 3.0; zoom <= 19; zoom++) {
      final clusters = MapClusterer.cluster(city, zoom);
      final ids = [
        for (final c in clusters) ...c.restaurants.map((r) => r.id),
      ];
      expect(ids, hasLength(500));
      expect(ids.toSet(), hasLength(500));

      final metresPerPixel =
          156543.03 * cos(47.5 * pi / 180) / pow(2, zoom);
      for (var i = 0; i < clusters.length; i++) {
        for (var j = i + 1; j < clusters.length; j++) {
          final dy = (clusters[i].latitude - clusters[j].latitude) * 111320;
          final dx = (clusters[i].longitude - clusters[j].longitude) *
              111320 *
              cos(47.5 * pi / 180);
          expect(
            sqrt(dx * dx + dy * dy) / metresPerPixel,
            greaterThan(MapStage.forZoom(zoom).groupingDistance * 0.95),
          );
        }
      }
    }
  });

  test('tapping a dot finds the zoom that splits it', () {
    final pair = [_at('a', 47.5, 19.05), _at('b', 47.501, 19.05)];
    final dot = MapClusterer.cluster(pair, 11).single;
    final zoom = MapClusterer.splitZoom(dot, 11)!;
    expect(MapClusterer.cluster(pair, zoom), hasLength(2));
    expect(MapClusterer.cluster(pair, zoom - 1), hasLength(1));

    final sameSpot = [_at('a', 47.5, 19.05), _at('b', 47.5, 19.05)];
    expect(
      MapClusterer.splitZoom(MapClusterer.cluster(sameSpot, 11).single, 11),
      isNull,
    );
  });

  test('areas handle growth and the 180° line', () {
    const budapest = MapArea(south: 47, west: 19, north: 48, east: 20);
    expect(budapest.expanded(0.5).containsArea(budapest), isTrue);
    expect(budapest.containsArea(budapest.expanded(0.5)), isFalse);

    const fiji = MapArea(south: -20, west: 177, north: -15, east: -178);
    expect(fiji.contains(-18, 179), isTrue);
    expect(fiji.contains(-18, 0), isFalse);
    expect(fiji.expanded(0.5).containsArea(fiji), isTrue);

    const world = MapArea(south: -80, west: -170, north: 80, east: 170);
    expect(world.expanded(0.5).containsArea(budapest), isTrue);
  });

  test('map style is valid and hides other places at every level', () {
    for (final brightness in Brightness.values) {
      for (final stage in MapStage.values) {
        final rules =
            jsonDecode(CleanMapStyle.json(brightness, stage)) as List<dynamic>;
        bool hides(String feature, String? element) => rules.any((dynamic r) {
              final rule = r as Map<String, dynamic>;
              return rule['featureType'] == feature &&
                  rule['elementType'] == element &&
                  (rule['stylers'] as List<dynamic>)
                      .any((dynamic s) => (s as Map)['visibility'] == 'off');
            });
        expect(hides('poi', null), isTrue);
        expect(hides('transit', null), isTrue);
        expect(hides('road', 'labels'), stage != MapStage.street);
      }
    }
  });
}
