import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quaterno/widgets/quaterno_mark.dart';

/// Animates only while the first real gallery snapshot is being read.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, this.onComplete, this.ready});
  final Future<void>? ready;
  final VoidCallback? onComplete;
  static const background = Color(0xff5146b9);
  static const mint = Color(0xff99f0cd);

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
        value: 0,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !notified) {
          notified = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onComplete?.call();
          });
        }
      });
  bool notified = false;
  bool startScheduled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = 1;
    } else if (!startScheduled &&
        !_motion.isAnimating &&
        !_motion.isCompleted) {
      startScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (widget.ready != null) await widget.ready;
        if (mounted && !MediaQuery.disableAnimationsOf(context)) {
          _motion.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: StartupScreen.background,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: StartupScreen.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Semantics(
              label: 'Quaterno',
              excludeSemantics: true,
              child: AnimatedBuilder(
                key: const ValueKey('startup-logo'),
                animation: _motion,
                builder: (context, _) {
                  final v = reduced ? 1.0 : _motion.value;
                  // The Q settles as the first letter of the name.
                  // It shrinks first; the word follows.
                  final settle = Curves.easeInOutCubic.transform(v);
                  final reveal = Curves.easeOutCubic.transform(
                    ((v - .4) / .6).clamp(0.0, 1.0),
                  );
                  // The native 288dp vector scales its artwork to 68%.
                  const initialSize = 288 * .68;
                  final size = initialSize + (65 - initialSize) * settle;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          height: initialSize,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                key: const ValueKey('startup-mark'),
                                width: size,
                                height: size,
                                child: const CustomPaint(
                                  painter: QuaternoMarkPainter(),
                                ),
                              ),
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: reveal,
                                  child: Opacity(
                                    key: const ValueKey('startup-word-reveal'),
                                    opacity: reveal,
                                    child: Transform.translate(
                                      offset: Offset(-24 * (1 - reveal), 0),
                                      child: const Text(
                                        'uaterno',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontFamily: 'SpaceGrotesk',
                                          fontSize: 43,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -1.6,
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(0, 58 + 10 * (1 - reveal)),
                        child: Opacity(
                          opacity: reveal,
                          child: const Text(
                            'Cargando tus apuntes.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xffe9e3ff),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
