import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'design.dart';
import 'album.dart';

export 'album.dart' show Album, channel;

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
    MargenApp(
      entranceReady: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
    ),
  );
}

/// Theme, language and the light/dark transition.
class MargenApp extends StatefulWidget {
  const MargenApp({super.key, this.entranceReady});
  final Future<void>? entranceReady;
  @override
  State<MargenApp> createState() => _MargenAppState();
}

class _MargenAppState extends State<MargenApp>
    with SingleTickerProviderStateMixin {
  ThemeMode mode = ThemeMode.system;
  final screen = GlobalKey();
  Offset? lastTouch;
  ui.Image? oldScreen;
  late final reveal =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 520),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(dropOldScreen);
      });

  void dropOldScreen() {
    oldScreen?.dispose();
    oldScreen = null;
  }

  @override
  void dispose() {
    reveal.dispose();
    dropOldScreen();
    super.dispose();
  }

  bool userChanged = false;

  @override
  void initState() {
    super.initState();
    restoreTheme();
  }

  Future<void> restoreTheme() async {
    try {
      final saved = await channel.invokeMethod<String>('getTheme');
      if (mounted && !userChanged && (saved == 'paper' || saved == 'ink')) {
        setState(
          () => mode = saved == 'ink' ? ThemeMode.dark : ThemeMode.light,
        );
      }
    } catch (_) {}
  }

  void toggleTheme(bool dark) {
    userChanged = true;
    final boundary = screen.currentContext?.findRenderObject();
    dropOldScreen();
    if (boundary is RenderRepaintBoundary &&
        !MediaQuery.disableAnimationsOf(screen.currentContext!)) {
      oldScreen = boundary.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(screen.currentContext!),
      );
      reveal.forward(from: 0);
    }
    setState(() => mode = dark ? ThemeMode.light : ThemeMode.dark);
    channel
        .invokeMethod<void>('setTheme', dark ? 'paper' : 'ink')
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Quaterno',
    debugShowCheckedModeBanner: false,
    locale: const Locale('es'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('es'), Locale('en')],
    theme: margenTheme(),
    darkTheme: margenTheme(dark: true),
    themeMode: mode,
    themeAnimationDuration: Duration.zero,
    // The new theme opens as a circle from the button that was touched.
    builder: (context, child) => Listener(
      onPointerDown: (event) => lastTouch = event.position,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(key: screen, child: child),
          if (oldScreen != null)
            IgnorePointer(
              child: ClipPath(
                clipper: _OutsideCircle(
                  CurvedAnimation(parent: reveal, curve: Curves.easeInOutCubic),
                  lastTouch,
                ),
                child: RawImage(image: oldScreen, fit: BoxFit.fill),
              ),
            ),
        ],
      ),
    ),
    home: Album(
      onToggleTheme: toggleTheme,
      entranceReady: widget.entranceReady,
    ),
  );
}

/// Keeps what lies outside a circle that grows until it covers the screen.
class _OutsideCircle extends CustomClipper<Path> {
  final Animation<double> progress;
  final Offset? origin;
  _OutsideCircle(this.progress, this.origin) : super(reclip: progress);

  @override
  Path getClip(Size size) {
    final center = origin ?? size.topRight(Offset.zero);
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(
        Rect.fromCircle(
          center: center,
          radius: Offset(size.width, size.height).distance * progress.value,
        ),
      );
  }

  @override
  bool shouldReclip(_OutsideCircle old) => old.origin != origin;
}
