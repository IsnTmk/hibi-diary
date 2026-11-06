import 'package:flutter/material.dart';

import '../widgets/entry_image.dart';

class PhotoViewer extends StatefulWidget {
  final List<String> images;
  final int initialIndex;
  final void Function(String name)? onOpenEntry;
  const PhotoViewer({super.key, required this.images, this.initialIndex = 0, this.onOpenEntry});

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final PageController _pc = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.images.length}'),
        actions: [
          if (widget.onOpenEntry != null)
            IconButton(
              tooltip: '日記を開く',
              icon: const Icon(Icons.article_outlined),
              onPressed: () => widget.onOpenEntry!(widget.images[_index]),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pc,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(child: EntryImage(widget.images[i], fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
