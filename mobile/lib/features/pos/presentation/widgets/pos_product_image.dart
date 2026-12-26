import 'dart:io';

import 'package:flutter/material.dart';

class PosProductImage extends StatelessWidget {
  const PosProductImage({
    required this.imagePath,
    this.fallbackIconSize = 38,
    super.key,
  });

  final String? imagePath;
  final double fallbackIconSize;

  @override
  Widget build(BuildContext context) {
    final path = imagePath?.trim();

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: const Color(0xFFEAF2F8),
        child: SizedBox.expand(
          child: path == null || path.isEmpty
              ? _buildFallback()
              : Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildFallback();
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildFallback() {
    return Center(
      child: Icon(
        Icons.inventory_2_outlined,
        size: fallbackIconSize,
        color: const Color(0xFF164E75),
      ),
    );
  }
}
