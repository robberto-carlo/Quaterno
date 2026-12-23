import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/widgets/app_texts.dart';

/// Title of a bottom sheet, with its close button.
class SheetHeader extends StatelessWidget {
  final String title;
  final double size;
  const SheetHeader(this.title, {super.key, this.size = 26});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: TitleText(title, size)),
      IconButton(
        tooltip: 'Cerrar',
        onPressed: () => Navigator.pop(context),
        icon: Icon(
          Icons.close_rounded,
          color: AppPalette.of(context).secondary,
        ),
      ),
    ],
  );
}
