import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quaterno/services/thumbnail_cache.dart';
import 'package:quaterno/theme/app_palette.dart';

class PhotoImage extends StatefulWidget {
  final String uri;
  final int version;
  final ThumbnailCache cache;
  final bool large;
  const PhotoImage(
    this.uri, {
    super.key,
    required this.cache,
    this.version = 0,
    this.large = false,
  });
  @override
  State<PhotoImage> createState() => _PhotoImageState();
}

class _PhotoImageState extends State<PhotoImage> {
  late Future<Uint8List?> future = load();

  Future<Uint8List?> load() => widget.large
      ? widget.cache.fullImage(widget.uri)
      : widget.cache.get((widget.uri, widget.version));

  @override
  void didUpdateWidget(covariant PhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri ||
        oldWidget.version != widget.version ||
        oldWidget.large != widget.large ||
        oldWidget.cache != widget.cache) {
      future = load();
    }
  }

  Widget placeholder(BuildContext context, {bool failed = false}) => ColoredBox(
    color: AppPalette.of(context).tint,
    child: failed
        ? Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: AppPalette.of(context).secondary,
            ),
          )
        : null,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    key: ValueKey((widget.uri, widget.version, widget.large)),
    future: future,
    builder: (c, s) => s.hasData && s.connectionState == ConnectionState.done
        ? Image.memory(
            s.data!,
            fit: widget.large ? BoxFit.contain : BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder(c, failed: true),
          )
        : placeholder(c, failed: s.connectionState == ConnectionState.done),
  );
}
