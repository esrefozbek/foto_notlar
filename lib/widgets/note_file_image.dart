import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';

class NoteFileImage extends StatefulWidget {
  const NoteFileImage({
    super.key,
    required this.path,
    required this.fit,
    this.alignment = Alignment.center,
    this.width,
    this.height,
  });

  final String path;
  final BoxFit fit;
  final Alignment alignment;
  final double? width;
  final double? height;

  @override
  State<NoteFileImage> createState() => _NoteFileImageState();
}

class _NoteFileImageState extends State<NoteFileImage> {
  late Future<Uint8List> _webBytes;

  @override
  void initState() {
    super.initState();
    _webBytes = NoteFileStorage.readBytes(widget.path);
  }

  @override
  void didUpdateWidget(covariant NoteFileImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _webBytes = NoteFileStorage.readBytes(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return Image.file(
        File(widget.path),
        fit: widget.fit,
        alignment: widget.alignment,
        width: widget.width,
        height: widget.height,
      );
    }
    return FutureBuilder<Uint8List>(
      future: _webBytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Icon(Icons.broken_image_outlined));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return Image.memory(
          snapshot.data!,
          fit: widget.fit,
          alignment: widget.alignment,
          width: widget.width,
          height: widget.height,
        );
      },
    );
  }
}
