import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'design.dart';

typedef PhotoKey = (String, int);
PhotoKey photoKey(Map p) => (p['src'] as String, p['version'] as int? ?? 0);

/// Reuse in-flight and decoded thumbnails without writing private photos to disk.
class ThumbnailCache {
  final int capacity;
  final MethodChannel channel;
  ThumbnailCache(this.channel, {this.capacity = 24}) : assert(capacity > 0);
  final _entries = <PhotoKey, Future<Uint8List?>>{};

  Future<Uint8List?> get(PhotoKey key) {
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    late final Future<Uint8List?> request;
    request = channel
        .invokeMethod<Uint8List>('image', {'id': key.$1, 'size': 720})
        .then(
          (bytes) {
            if (identical(_entries[key], request)) {
              if (bytes == null) {
                _entries.remove(key);
              } else {
                _entries[key] = SynchronousFuture(bytes);
              }
            }
            return bytes;
          },
          onError: (Object _, StackTrace _) {
            if (identical(_entries[key], request)) _entries.remove(key);
            return null;
          },
        );
    _entries[key] = request;
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
    return request;
  }

  Future<Uint8List?> fullImage(String uri) =>
      channel.invokeMethod<Uint8List>('image', {'id': uri, 'size': 2400});

  void retain(Set<PhotoKey> visible) {
    _entries.removeWhere((key, _) => !visible.contains(key));
  }
}

class Photo extends StatefulWidget {
  final String uri;
  final int version;
  final ThumbnailCache cache;
  final bool large;
  const Photo(
    this.uri, {
    super.key,
    required this.cache,
    this.version = 0,
    this.large = false,
  });
  @override
  State<Photo> createState() => _PhotoState();
}

class _PhotoState extends State<Photo> {
  late Future<Uint8List?> future = load();

  Future<Uint8List?> load() => widget.large
      ? widget.cache.fullImage(widget.uri)
      : widget.cache.get((widget.uri, widget.version));

  @override
  void didUpdateWidget(covariant Photo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri ||
        oldWidget.version != widget.version ||
        oldWidget.large != widget.large ||
        oldWidget.cache != widget.cache) {
      future = load();
    }
  }

  Widget placeholder(BuildContext context, {bool failed = false}) => ColoredBox(
    color: MargenPalette.of(context).tint,
    child: failed
        ? Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: MargenPalette.of(context).secondary,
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
