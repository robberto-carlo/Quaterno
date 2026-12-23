import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/touch_feedback.dart';

/// Round icon button of the header.
class ActionIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const ActionIconButton(this.icon, this.tooltip, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap == null
          ? null
          : () {
              touchFeedback();
              onTap!();
            },
      icon: Icon(
        icon,
        color: onTap == null ? palette.secondary : palette.text,
        size: 23,
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.all(10),
        shape: const CircleBorder(),
      ),
    );
  }
}
