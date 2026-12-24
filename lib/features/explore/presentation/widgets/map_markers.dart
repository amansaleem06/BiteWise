import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../app/theme/app_colors.dart';

/// Draws the three TasteBump markers: numbered dot, simple pin, photo.
abstract final class MapMarkers {
  static const _maroon = Color(0xFF6B1A22);
  static const _cream = AppColors.cream;

  static final _cache = <String, BitmapDescriptor>{};

  /// Numbered dot with a soft halo, slightly larger for busier areas.
  static Future<BitmapDescriptor> dot(int count, double pixelRatio) =>
      _cached('dot-$count-$pixelRatio', () {
        final radius = count < 10 ? 18.0 : (count < 100 ? 21.0 : 25.0);
        final size = Size.square((radius + 8) * 2);
        final center = size.center(Offset.zero);
        return _render(size, pixelRatio, (canvas) {
          canvas
            ..drawCircle(
              center,
              radius + 8,
              Paint()..color = _maroon.withValues(alpha: 0.18),
            )
            ..drawCircle(center, radius + 2, Paint()..color = _cream)
            ..drawCircle(center, radius, Paint()..color = _maroon);
          _text(canvas, count > 999 ? '999+' : '$count', center, 15, _cream);
        });
      });

  /// Simple maroon pin with a fork and knife.
  static Future<BitmapDescriptor> pin(
    double pixelRatio, {
    bool selected = false,
  }) =>
      _cached('pin-$selected-$pixelRatio', () {
        final scale = selected ? 1.25 : 1.0;
        return _render(Size(38 * scale, 48 * scale), pixelRatio, (canvas) {
          canvas.scale(scale);
          final path = Path()
            ..moveTo(19, 46)
            ..cubicTo(15, 38, 3, 31, 3, 18.5)
            ..arcToPoint(
              const Offset(35, 18.5),
              radius: const Radius.circular(16),
            )
            ..cubicTo(35, 31, 23, 38, 19, 46)
            ..close();
          canvas
            ..drawPath(path, Paint()..color = _maroon)
            ..drawPath(
              path,
              Paint()
                ..color = _cream
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round
                ..strokeWidth = 2,
            );
          _fork(canvas, const Offset(19, 18.5), 18, _cream);
        });
      });

  /// Round photo with a rating underneath. Falls back to a fork and knife when
  /// the restaurant has no picture, and hides the rating when it has none.
  ///
  /// Not cached here: the caller keeps it for as long as the photo is needed.
  static Future<BitmapDescriptor> photo({
    required double pixelRatio,
    ui.Image? image,
    double? rating,
    bool selected = false,
  }) {
    final scale = selected ? 1.18 : 1.0;
    return _render(Size(60 * scale, 68 * scale), pixelRatio, (canvas) {
      canvas.scale(scale);
      const center = Offset(30, 29);
      canvas
        ..drawCircle(center, 28, Paint()..color = _cream)
        ..drawCircle(center, 26, Paint()..color = _maroon)
        ..drawCircle(center, 22.5, Paint()..color = _cream);
      if (image == null) {
        _fork(canvas, center, 24, _maroon);
      } else {
        final photo = Rect.fromCircle(center: center, radius: 21.5);
        canvas
          ..save()
          ..clipPath(Path()..addOval(photo));
        paintImage(
          canvas: canvas,
          rect: photo,
          image: image,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        );
        canvas.restore();
      }
      if (rating == null) return;
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(30, 57), width: 44, height: 19),
        const Radius.circular(10),
      );
      canvas
        ..drawRRect(pill, Paint()..color = _cream)
        ..drawRRect(
          pill,
          Paint()
            ..color = _maroon.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke,
        );
      _icon(canvas, Icons.star_rounded, const Offset(18, 57), 13, _maroon);
      _text(
        canvas,
        rating.toStringAsFixed(1),
        const Offset(35, 57),
        12,
        _maroon,
      );
    });
  }

  static Future<BitmapDescriptor> _cached(
    String key,
    Future<BitmapDescriptor> Function() build,
  ) async =>
      _cache[key] ??= await build();

  static void _fork(Canvas canvas, Offset center, double size, Color color) =>
      _icon(canvas, Icons.restaurant_rounded, center, size, color);

  static void _icon(
    Canvas canvas,
    IconData icon,
    Offset center,
    double size,
    Color color,
  ) =>
      _paintCentered(
        canvas,
        TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: size,
            height: 1,
            color: color,
          ),
        ),
        center,
      );

  static void _text(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    Color color,
  ) =>
      _paintCentered(
        canvas,
        TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            height: 1,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        center,
      );

  static void _paintCentered(Canvas canvas, TextSpan span, Offset center) {
    final painter = TextPainter(text: span, textDirection: TextDirection.ltr)
      ..layout();
    painter
      ..paint(canvas, center - painter.size.center(Offset.zero))
      ..dispose();
  }

  static Future<BitmapDescriptor> _render(
    Size size,
    double pixelRatio,
    void Function(Canvas canvas) paint,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    paint(canvas);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    picture.dispose();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) return BitmapDescriptor.defaultMarker;
    return BitmapDescriptor.bytes(
      bytes.buffer.asUint8List(),
      width: size.width,
      height: size.height,
    );
  }
}
