import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/image_store.dart';

/// Displays an image from the ImageStore by file name.
class EntryImage extends StatelessWidget {
  final String name;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const EntryImage(
    this.name, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final w = FutureBuilder<Uint8List?>(
      future: ImageStore.instance.read(name),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(width: width, height: height, color: const Color(0xFFF2F2F2));
        }
        final data = snap.data;
        if (data == null) {
          return Container(
            width: width,
            height: height,
            color: const Color(0xFFF2F2F2),
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
          );
        }
        return Image.memory(
          data,
          fit: fit,
          width: width,
          height: height,
          gaplessPlayback: true,
          cacheWidth: fit == BoxFit.cover && width != null && width! < 300 ? 300 : null,
        );
      },
    );
    if (borderRadius != null) return ClipRRect(borderRadius: borderRadius!, child: w);
    return w;
  }
}
