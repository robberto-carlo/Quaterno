import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/touch_feedback.dart';

/// The main button of forms and cards: filled, outlined or red.
class AppButton extends StatefulWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  const AppButton(
    this.text,
    this.onTap, {
    super.key,
    this.icon,
    this.primary = false,
    this.danger = false,
  });
  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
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
                  : AppPalette.brand.withValues(alpha: .1),
              highlightColor: primary
                  ? Colors.white12
                  : AppPalette.brand.withValues(alpha: .06),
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
