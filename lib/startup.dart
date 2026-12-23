import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Animates only while the first real gallery snapshot is being read.
class QuaternoStartup extends StatefulWidget {
  const QuaternoStartup({super.key, this.onComplete, this.ready});
  final Future<void>? ready;
  final VoidCallback? onComplete;
  static const background = Color(0xff5146b9);
  static const mint = Color(0xff99f0cd);

  @override
  State<QuaternoStartup> createState() => _QuaternoStartupState();
}

class _QuaternoStartupState extends State<QuaternoStartup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2000),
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
        systemNavigationBarColor: QuaternoStartup.background,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: QuaternoStartup.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-.42, -.38),
              radius: 1.16,
              colors: [
                Color(0xff7561d2),
                QuaternoStartup.background,
                Color(0xff30287d),
              ],
              stops: [0, .48, 1],
            ),
          ),
          child: SizedBox.expand(
            child: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: 'Quaterno',
                        excludeSemantics: true,
                        child: AnimatedBuilder(
                          key: const ValueKey('startup-logo'),
                          animation: _motion,
                          builder: (context, _) {
                            final t = reduced
                                ? 1.0
                                : Curves.easeInOutCubic.transform(
                                    ((_motion.value - .25) / .75).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                  );
                            final reveal = ((t - .12) / .88).clamp(0.0, 1.0);
                            final size = 132 - 67 * t;
                            return FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                height: 132,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      key: const ValueKey('startup-mark'),
                                      width: size,
                                      height: size,
                                      child: CustomPaint(
                                        painter: QuaternoMarkPainter(
                                          pulse: 1 - t,
                                        ),
                                      ),
                                    ),
                                    ClipRect(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        widthFactor: reveal,
                                        child: Opacity(
                                          key: const ValueKey(
                                            'startup-word-reveal',
                                          ),
                                          opacity: reveal,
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
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 17),
                      const Text(
                        'Cargando tus apuntes.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xffe9e3ff),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Same open-ring Q as the launch icon; the mint bookmark settles as the wordmark appears.
class QuaternoMarkPainter extends CustomPainter {
  final double pulse;
  final Color primary, secondary, tail;
  const QuaternoMarkPainter({
    this.pulse = 0,
    this.primary = Colors.white,
    this.secondary = const Color(0xffdadfff),
    this.tail = QuaternoStartup.mint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fit = math.min(size.width, size.height) / 100;
    canvas.translate(
      (size.width - 100 * fit) / 2,
      (size.height - 100 * fit) / 2,
    );
    canvas.scale(fit);
    final arc = Rect.fromCircle(center: const Offset(48, 46), radius: 31);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5
      ..strokeCap = StrokeCap.round
      ..color = primary;
    const radians = math.pi / 180;
    canvas.drawArc(arc, 60 * radians, 210 * radians, false, stroke);
    canvas.drawArc(
      arc,
      270 * radians,
      118 * radians,
      false,
      stroke..color = secondary,
    );
    canvas.drawLine(
      const Offset(58, 56),
      Offset(80 + 2 * pulse, 78 + 2 * pulse),
      stroke..color = tail,
    );
  }

  @override
  bool shouldRepaint(QuaternoMarkPainter oldDelegate) =>
      oldDelegate.pulse != pulse ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.tail != tail;
}
