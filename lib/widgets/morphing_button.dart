import 'package:flutter/material.dart';
import 'package:quaterno/utils/touch_feedback.dart';

/// Floating button that turns from a plain "+" into a labelled action in place.
class MorphingButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final String? label;
  final VoidCallback? onTap;
  const MorphingButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.label,
    required this.onTap,
  });
  @override
  State<MorphingButton> createState() => _MorphingButtonState();
}

class _MorphingButtonState extends State<MorphingButton> {
  bool pressed = false;
  // Kept while the button narrows, so the word leaves instead of vanishing.
  late String label = widget.label ?? '';

  @override
  void didUpdateWidget(MorphingButton old) {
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
