import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:margen/services/platform_channel.dart';
import 'package:margen/services/thumbnail_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(platformChannel, null));

  test(
    'thumbnail requests share pending work and reuse completed bytes',
    () async {
      final pending = Completer<Uint8List>();
      var calls = 0;
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        expect(call.method, 'image');
        expect(call.arguments['size'], 720);
        calls++;
        return pending.future;
      });
      final cache = ThumbnailCache(platformChannel);
      final first = cache.get(('photo', 1));
      final second = cache.get(('photo', 1));
      expect(identical(first, second), isTrue);
      pending.complete(Uint8List.fromList([1, 2, 3]));
      final bytes = await first;
      expect(identical(await cache.get(('photo', 1)), bytes), isTrue);
      expect(calls, 1);
    },
  );

  test(
    'versions, access list, and capacity invalidate thumbnail entries',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(platformChannel, (call) async {
        calls.add(call.arguments['id'] as String);
        return Uint8List.fromList([1]);
      });
      final cache = ThumbnailCache(platformChannel, capacity: 2);
      await cache.get(('photo', 1));
      await cache.get(('photo', 2));
      await cache.get(('other', 1));
      await cache.get(('photo', 1));
      expect(calls, ['photo', 'photo', 'other', 'photo']);
      cache.retain({('other', 1)});
      await cache.get(('other', 1));
      await cache.get(('photo', 1));
      expect(calls, ['photo', 'photo', 'other', 'photo', 'photo']);
    },
  );

  test('failed thumbnail is not stuck in the cache', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(platformChannel, (_) async {
      if (++calls == 1) throw PlatformException(code: 'media');
      return Uint8List.fromList([1]);
    });
    final cache = ThumbnailCache(platformChannel);
    expect(await cache.get(('photo', 1)), isNull);
    expect(await cache.get(('photo', 1)), isNotNull);
    expect(calls, 2);
  });
}
