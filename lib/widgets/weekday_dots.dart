import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/date_time.dart';

/// The week at a glance: the days a subject meets are filled with its color.
class WeekdayDots extends StatelessWidget {
  final Set<int> active;
  final Color color;
  const WeekdayDots(this.active, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final size = MediaQuery.textScalerOf(context).scale(17);
    return Semantics(
      label: [
        for (int d = 1; d <= 7; d++)
          if (active.contains(d)) weekdayNames[d - 1],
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
