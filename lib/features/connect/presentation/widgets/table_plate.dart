import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

/// A plate seen from above. Half of it stays empty until a friend joins.
class TablePlate extends StatelessWidget {
  const TablePlate({
    super.key,
    this.imageUrl,
    required this.size,
    this.full = true,
  });

  final String? imageUrl;
  final double size;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    final food = url == null || url.isEmpty
        ? _placeholder()
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, __) => _placeholder(),
            errorWidget: (_, __, ___) => _placeholder(),
          );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.09),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.cream,
          border: Border.all(color: AppColors.outlineLight),
        ),
        child: ClipOval(
          child: Stack(
            fit: StackFit.expand,
            children: [
              food,
              if (!full)
                Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    heightFactor: 1,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: AppColors.secondaryLight,
                        border: Border(
                          left: BorderSide(color: AppColors.cream, width: 2),
                        ),
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        size: size * 0.18,
                        color: AppColors.accentDark,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
        color: AppColors.primaryLight,
        child: Icon(
          Icons.restaurant_rounded,
          size: size * 0.28,
          color: AppColors.primaryDark,
        ),
      );
}
