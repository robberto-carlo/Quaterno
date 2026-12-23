import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/touch_feedback.dart';

class BottomDock extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const BottomDock({super.key, required this.selected, required this.onSelect});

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
    final palette = AppPalette.of(context);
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
                          child: _DockItem(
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
class _DockItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _DockItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem>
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
    final palette = AppPalette.of(context);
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
