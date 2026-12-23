import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
