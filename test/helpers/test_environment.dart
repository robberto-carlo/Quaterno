import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaterno/services/platform_channel.dart';

/// Answers the calls to Android during the current test.
void mockPlatform(Future<Object?>? Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(platformChannel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(platformChannel, null));
}

/// Sets the size of the screen until the current test ends.
Future<void> setScreenSize(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}
