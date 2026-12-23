import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'agenda.dart';
import 'subject_art.dart';

const ink = Color(0xff20263e);
const paper = Color(0xfffafaff);
const blue = Color(0xff4b55c8);
const mint = Color(0xffd9f3e9);
const muted = Color(0xff535e74);
const line = Color(0xffe1e4ee);

class MargenPalette {
  final bool dark;
  const MargenPalette(this.dark);
  static MargenPalette of(BuildContext context) =>
      MargenPalette(Theme.of(context).brightness == Brightness.dark);
  Color get background =>
      dark ? const Color(0xff1c2030) : const Color(0xfff6f3ed);
  Color get surface => dark ? const Color(0xff262b3c) : const Color(0xffffffff);
  Color get text => dark ? const Color(0xfff4f0ec) : const Color(0xff161d2e);
  Color get secondary =>
      dark ? const Color(0xffb3b9c9) : const Color(0xff3d4659);
  Color get accent => dark ? const Color(0xffb5a5ff) : const Color(0xff5149b9);
  Color get border => dark ? const Color(0xff343b4f) : const Color(0xffc4bdca);
  Color get tint => dark ? const Color(0xff32344d) : const Color(0xffe7e2f9);
  Color get danger => dark ? const Color(0xffff8388) : const Color(0xffb42a37);

  /// Solid red that keeps white text readable in both themes.
  Color get dangerFill =>
      dark ? const Color(0xffcf3a45) : const Color(0xffc4313d);
  Color get dangerTint =>
      dark ? const Color(0xff452a38) : const Color(0xfff8dfde);
}

ThemeData margenTheme({bool dark = false}) {
  final p = MargenPalette(dark);
  final brightness = dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: blue, brightness: brightness)
      .copyWith(
        surface: p.surface,
        onSurface: p.text,
        primary: p.accent,
        onPrimary: dark ? const Color(0xff211b3d) : Colors.white,
        outline: p.border,
        onSurfaceVariant: p.secondary,
        error: p.danger,
        onError: dark ? const Color(0xff3b0d10) : Colors.white,
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: p.background,
    colorScheme: scheme,
    textTheme: TextTheme(
      bodyMedium: TextStyle(color: p.text, height: 1.45),
      bodySmall: TextStyle(color: p.secondary, height: 1.35),
      labelLarge: const TextStyle(fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.background,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: TextStyle(
        color: p.text,
        fontFamily: 'SpaceGrotesk',
        fontWeight: FontWeight.w600,
        fontSize: 23,
        height: 1.2,
        letterSpacing: -.4,
      ),
    ),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.surface),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

class MargenDock extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const MargenDock({super.key, required this.selected, required this.onSelect});

  static const labels = ['Inicio', 'Materias', 'Horario'];
  static const inactiveIcons = [
    Icons.home_outlined,
    Icons.auto_stories_outlined,
    Icons.calendar_month_outlined,
  ];
  static const activeIcons = [
    Icons.home_rounded,
    Icons.auto_stories_rounded,
    Icons.calendar_month_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = MargenPalette.of(context);
    return Material(
      color: palette.background,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.border, width: .7)),
        ),
        child: SafeArea(
          top: false,
          child: Stack(
            children: [
              // One pill travels between tabs, so the eye follows the change.
              Positioned.fill(
                child: AnimatedAlign(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment(selected - 1, -1),
                  child: FractionallySizedBox(
                    widthFactor: 1 / labels.length,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        key: const ValueKey('dock-pill'),
                        margin: const EdgeInsets.only(top: 4),
                        width: 58,
                        height: 32,
                        decoration: BoxDecoration(
                          color: palette.tint,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (int i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: selected == i,
                        button: true,
                        child: Tooltip(
                          message: labels[i],
                          child: _DockTarget(
                            icon: selected == i
                                ? activeIcons[i]
                                : inactiveIcons[i],
                            label: labels[i],
                            selected: selected == i,
                            onTap: () {
                              touchFeedback();
                              onSelect(i);
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keep the whole cell tappable, but constrain visual feedback to the icon.
class _DockTarget extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _DockTarget({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_DockTarget> createState() => _DockTargetState();
}

class _DockTargetState extends State<_DockTarget>
    with SingleTickerProviderStateMixin {
  bool pressed = false;
  bool focused = false;
  bool hovered = false;
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = MargenPalette.of(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final color = widget.selected ? palette.accent : palette.secondary;
    final duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return InkWell(
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      onTap: () {
        pulse.forward(from: 0);
        widget.onTap();
      },
      onHighlightChanged: (value) => setState(() => pressed = value),
      onFocusChange: (value) => setState(() => focused = value),
      onHover: (value) => setState(() => hovered = value),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: pulse,
                  builder: (context, _) {
                    final t = pulse.value;
                    final strength = pressed
                        ? 1.0
                        : t < .5
                        ? 1.0
                        : (2 * (1 - t));
                    final alpha = strength > 0
                        ? strength * (palette.dark ? .42 : .28)
                        : (focused || hovered ? .13 : 0.0);
                    final scale = reducedMotion || pressed
                        ? 1.0
                        : .78 +
                              .22 *
                                  Curves.easeOut.transform(
                                    (t * 3).clamp(0.0, 1.0),
                                  );
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        key: ValueKey('dock-feedback-${widget.icon.codePoint}'),
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: palette.accent.withValues(alpha: alpha),
                        ),
                      ),
                    );
                  },
                ),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: Tween(begin: .6, end: 1.0).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    widget.icon,
                    key: ValueKey(widget.icon),
                    color: color,
                    size: 24,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 1),
            ExcludeSemantics(
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  color: color,
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: widget.selected
                      ? FontWeight.w800
                      : FontWeight.w600,
                ),
                child: Text(
                  widget.label,
                  // Like Material's bar: large text must not eat the content.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.3),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void touchFeedback({bool confirm = false}) {
  if (confirm) {
    HapticFeedback.lightImpact();
    SystemSound.play(SystemSoundType.click);
  } else {
    HapticFeedback.selectionClick();
  }
}

/// The week at a glance: the days a subject meets are filled with its color.
class WeekDays extends StatelessWidget {
  final Set<int> active;
  final Color color;
  const WeekDays(this.active, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    final palette = MargenPalette.of(context);
    final size = MediaQuery.textScalerOf(context).scale(17);
    return Semantics(
      label: [
        for (int d = 1; d <= 7; d++)
          if (active.contains(d)) days[d - 1],
      ].join(', '),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int d = 1; d <= 7; d++)
              Container(
                width: size,
                height: size,
                margin: const EdgeInsets.only(right: 1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active.contains(d) ? color : null,
                ),
                child: Text(
                  'LMMJVSD'[d - 1],
                  style: TextStyle(
                    color: active.contains(d)
                        ? Colors.white
                        : palette.secondary,
                    fontSize: 10,
                    height: 1,
                    fontWeight: active.contains(d)
                        ? FontWeight.w800
                        : FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Floating button that turns from a plain "+" into a labelled action in place.
class MorphButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final String? label;
  final VoidCallback? onTap;
  const MorphButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.label,
    required this.onTap,
  });
  @override
  State<MorphButton> createState() => _MorphButtonState();
}

class _MorphButtonState extends State<MorphButton> {
  bool pressed = false;
  // Kept while the button narrows, so the word leaves instead of vanishing.
  late String label = widget.label ?? '';

  @override
  void didUpdateWidget(MorphButton old) {
    super.didUpdateWidget(old);
    label = widget.label ?? label;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    Duration time(int ms) =>
        reduced ? Duration.zero : Duration(milliseconds: ms);
    return AnimatedScale(
      scale: pressed ? .9 : 1,
      duration: time(130),
      curve: Curves.easeOut,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: widget.label != null,
        child: Semantics(
          button: true,
          child: Material(
            color: scheme.primary,
            elevation: pressed ? 1 : 4,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onHighlightChanged: (value) => setState(() => pressed = value),
              onTap: widget.onTap == null
                  ? null
                  : () {
                      touchFeedback();
                      widget.onTap!();
                    },
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: time(220),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween(begin: .6, end: 1.0).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Icon(
                        widget.icon,
                        key: ValueKey(widget.icon),
                        size: 26,
                        color: scheme.onPrimary,
                      ),
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.label == null ? 0 : 1),
                      duration: time(240),
                      curve: Curves.easeInOutCubic,
                      builder: (context, open, child) => open == 0
                          ? const SizedBox.shrink()
                          : ClipRect(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: open,
                                heightFactor: 1,
                                child: Opacity(opacity: open, child: child),
                              ),
                            ),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8, right: 5),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PressButton extends StatefulWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  const PressButton(
    this.text,
    this.onTap, {
    super.key,
    this.icon,
    this.primary = false,
    this.danger = false,
  });
  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final palette = MargenPalette.of(context);
    final enabled = widget.onTap != null;
    final primary = widget.primary;
    final foreground = widget.danger ? palette.danger : palette.text;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 110);
    const radius = BorderRadius.all(Radius.circular(18));
    return Semantics(
      button: true,
      enabled: enabled,
      child: Padding(
        padding: EdgeInsets.only(bottom: primary ? 5 : 0),
        child: AnimatedContainer(
          duration: duration,
          transform: Matrix4.translationValues(
            0,
            primary && pressed ? 4 : 0,
            0,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: primary ? null : palette.surface,
            gradient: primary
                ? LinearGradient(
                    colors: enabled
                        ? const [
                            Color(0xff4958d9),
                            Color(0xff6155d4),
                            Color(0xff7859cd),
                          ]
                        : const [Color(0xffa6a9bc), Color(0xffa6a9bc)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            border: primary ? null : Border.all(color: palette.border),
            boxShadow: primary && enabled && !pressed
                ? const [
                    BoxShadow(color: Color(0xff343c93), offset: Offset(0, 4)),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              splashColor: primary
                  ? Colors.white24
                  : blue.withValues(alpha: .1),
              highlightColor: primary
                  ? Colors.white12
                  : blue.withValues(alpha: .06),
              onHighlightChanged: (value) => setState(() => pressed = value),
              onTap: enabled
                  ? () {
                      touchFeedback(confirm: primary);
                      widget.onTap!();
                    }
                  : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(
                          widget.icon,
                          size: 21,
                          color: primary ? Colors.white : foreground,
                        ),
                        const SizedBox(width: 9),
                      ],
                      Flexible(
                        child: Text(
                          widget.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: primary
                                ? Colors.white
                                : enabled
                                ? foreground
                                : palette.secondary,
                          ),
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

const covers = [
  [Color(0xffe4e8ff), Color(0xff4c59c1)],
  [Color(0xffdcf2e8), Color(0xff257b60)],
  [Color(0xffffebcf), Color(0xff9a5a20)],
  [Color(0xfff1e3fa), Color(0xff8551a4)],
  [Color(0xfff9dfe3), Color(0xffa23855)],
  [Color(0xffd9edf5), Color(0xff236c91)],
  [Color(0xfff3edca), Color(0xff88721b)],
  [Color(0xffe1e6eb), Color(0xff4c5869)],
  // Saved covers store an index: only ever append here.
  [Color(0xffffe0d3), Color(0xffb0452a)],
  [Color(0xfffff0b8), Color(0xff8a6100)],
  [Color(0xffe8f3cc), Color(0xff54741a)],
  [Color(0xffd3f1f0), Color(0xff147575)],
  [Color(0xffdbe7ff), Color(0xff2459b8)],
  [Color(0xfff3dcee), Color(0xff8a2f76)],
  [Color(0xffeee0d4), Color(0xff74492c)],
  [Color(0xffdbe9dc), Color(0xff2f5d3a)],
];

/// Fill, text, edge and spine of a class: the same soft tint in both themes,
/// slightly dimmed on dark so it does not glare.
(Color, Color, Color, Color) classColors(List<Color> colors, bool dark) {
  final fill = Color.lerp(colors[0], colors[1], .14)!;
  return (
    dark ? Color.lerp(fill, Colors.black, .12)! : fill,
    Color.lerp(colors[1], Colors.black, dark ? .56 : .48)!,
    colors[1].withValues(alpha: .6),
    colors[1],
  );
}

List<Color> courseColors(String name, {int? index, CoverStyle? style}) =>
    name.isEmpty
    ? const [Color(0xffe9ebf0), muted]
    : covers[style?.colorIndex ??
          ((index ?? name.codeUnits.fold<int>(0, (a, b) => a + b)) % 4)];

/// A cover is independent of the subject's name, its schedule and its photos.
class CoverStyle {
  final int? colorIndex;
  final SubjectArt? art;
  final Uint8List? photo;
  const CoverStyle({this.colorIndex, this.art, this.photo});
  Map<String, dynamic> toJson() => {
    if (colorIndex != null) 'color': colorIndex,
    if (art != null) 'art': art!.name,
    if (photo != null) 'photo': base64Encode(photo!),
  };
  factory CoverStyle.fromJson(Map value) {
    final color = value['color'];
    final art = SubjectArt.values
        .where((a) => a.name == value['art'])
        .firstOrNull;
    Uint8List? photo;
    final encoded = value['photo'];
    if (encoded is String && encoded.length <= 500000) {
      try {
        final bytes = base64Decode(encoded);
        if (bytes.isNotEmpty) photo = bytes;
      } catch (_) {}
    }
    return CoverStyle(
      colorIndex: color is int && color >= 0 && color < covers.length
          ? color
          : null,
      art: art,
      photo: photo,
    );
  }
}

class NotebookCover extends StatelessWidget {
  final String name;
  final Widget? photo;
  final int? colorIndex;
  final CoverStyle? style;
  const NotebookCover(
    this.name, {
    super.key,
    this.photo,
    this.colorIndex,
    this.style,
  });
  @override
  Widget build(BuildContext context) {
    // Automatic photo covers are simple thumbnails, not a photo inside a book.
    if (photo != null && style == null) {
      return AspectRatio(
        aspectRatio: 1.16,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: photo,
          ),
        ),
      );
    }
    final colors = courseColors(name, index: colorIndex, style: style);
    final accent = colors[1];
    final vivid = Color.lerp(colors[0], accent, .42)!;
    return AspectRatio(
      aspectRatio: 1.16,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Container(
          decoration: BoxDecoration(
            color: MargenPalette.of(context).dark
                ? colors[0]
                : Color.lerp(colors[0], accent, .10),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(12),
              topRight: Radius.circular(23),
              bottomLeft: Radius.circular(12),
              bottomRight: Radius.circular(23),
            ),
            boxShadow: [
              BoxShadow(
                color: Color.lerp(accent, Colors.white, .60)!,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: -24,
                top: -35,
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: vivid.withValues(alpha: .36),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 12, color: accent),
              ),
              Positioned(
                left: 18,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 1.5,
                  color: accent.withValues(alpha: .25),
                ),
              ),
              if (style?.photo != null)
                Positioned.fill(
                  left: 12,
                  child: Image.memory(
                    style!.photo!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => CustomPaint(
                      painter: SubjectIllustration(
                        style?.art ?? subjectArt(name),
                        accent,
                        vivid,
                      ),
                    ),
                  ),
                ),
              if (style?.photo == null)
                Positioned.fill(
                  left: 24,
                  right: 9,
                  top: 11,
                  bottom: 11,
                  child: CustomPaint(
                    painter: SubjectIllustration(
                      style?.art ?? subjectArt(name),
                      accent,
                      vivid,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
