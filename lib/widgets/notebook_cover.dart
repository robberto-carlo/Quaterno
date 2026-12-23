import 'package:flutter/material.dart';
import 'package:quaterno/models/cover_style.dart';
import 'package:quaterno/models/subject_art.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/widgets/subject_illustration.dart';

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
    final colors = coverColorsFor(name, index: colorIndex, style: style);
    final accent = colors[1];
    final vivid = Color.lerp(colors[0], accent, .42)!;
    return AspectRatio(
      aspectRatio: 1.16,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Container(
          decoration: BoxDecoration(
            color: AppPalette.of(context).dark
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
