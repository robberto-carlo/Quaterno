import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quaterno/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL-Manrope.txt');
    yield LicenseEntryWithLineBreaks(['Manrope'], text);
    yield LicenseEntryWithLineBreaks([
      'SpaceGrotesk',
    ], await rootBundle.loadString('assets/fonts/OFL-SpaceGrotesk.txt'));
  });
  runApp(
    QuaternoApp(
      entranceReady: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
    ),
  );
}
