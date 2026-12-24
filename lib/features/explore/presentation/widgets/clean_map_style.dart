import 'dart:convert';

import 'package:flutter/material.dart';

import '../../domain/services/map_clusterer.dart';

/// Calm TasteBump map colours. Applied inside the app, so it needs no map ID
/// or styling setup in Google Cloud.
///
/// Shops, transit and other places are hidden so only TasteBump restaurants
/// stand out. Street names appear once the viewer is close enough to need them.
abstract final class CleanMapStyle {
  static final _cache = <(Brightness, MapStage), String>{};

  static String json(Brightness brightness, MapStage stage) =>
      _cache[(brightness, stage)] ??= jsonEncode(
        _rules(brightness == Brightness.dark ? _dark : _light, stage),
      );

  static const _light = (
    land: '#F3EADC',
    block: '#EDE2D1',
    road: '#FFFDF8',
    mainRoad: '#FFFFFF',
    water: '#B3CDD4',
    park: '#CBD7B9',
    text: '#6B5752',
    halo: '#FDF8F1',
  );

  static const _dark = (
    land: '#211615',
    block: '#271A19',
    road: '#3A2A28',
    mainRoad: '#4A3633',
    water: '#1B2C33',
    park: '#24301F',
    text: '#C9B8B0',
    halo: '#1A0F0F',
  );

  static List<Map<String, Object>> _rules(
    ({
      String land,
      String block,
      String road,
      String mainRoad,
      String water,
      String park,
      String text,
      String halo,
    }) c,
    MapStage stage,
  ) {
    Map<String, Object> rule(
      String? feature,
      String? element,
      Map<String, Object> styler,
    ) =>
        {
          if (feature != null) 'featureType': feature,
          if (element != null) 'elementType': element,
          'stylers': [styler],
        };
    const off = {'visibility': 'off'};
    const on = {'visibility': 'on'};

    return [
      rule(null, 'geometry', {'color': c.land}),
      rule(null, 'labels.icon', off),
      rule(null, 'labels.text.fill', {'color': c.text}),
      rule(null, 'labels.text.stroke', {'color': c.halo}),
      rule('administrative', 'geometry', off),
      rule('administrative.land_parcel', null, off),
      if (stage == MapStage.city)
        rule('administrative.neighborhood', null, off),
      rule('landscape.man_made', 'geometry', {'color': c.block}),
      rule('poi', null, off),
      rule('poi.park', 'geometry', on),
      rule('poi.park', 'geometry', {'color': c.park}),
      rule('transit', null, off),
      rule('road', 'geometry.fill', {'color': c.road}),
      rule('road', 'geometry.stroke', off),
      rule('road.arterial', 'geometry.fill', {'color': c.mainRoad}),
      rule('road.highway', 'geometry.fill', {'color': c.mainRoad}),
      if (stage != MapStage.street) rule('road', 'labels', off),
      rule('water', 'geometry', {'color': c.water}),
      rule('water', 'labels', off),
    ];
  }
}
