import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';

/// Headings of screens, sheets and cards.
class TitleText extends StatelessWidget {
  final String text;
  final double size;
  const TitleText(this.text, this.size, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: AppPalette.of(context).text,
      fontFamily: 'SpaceGrotesk',
      fontWeight: FontWeight.w600,
      fontSize: size,
      height: 1.13,
      letterSpacing: -size * .018,
    ),
  );
}

/// Secondary text: explanations, dates and counts.
class BodyText extends StatelessWidget {
  final String text;
  const BodyText(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 14,
      height: 1.45,
      color: AppPalette.of(context).secondary,
    ),
  );
}
