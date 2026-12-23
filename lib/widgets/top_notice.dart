import 'dart:async';
import 'package:flutter/material.dart';
import 'package:margen/theme/app_palette.dart';

OverlayEntry? _current;

void hideTopNotice() {
  _current?.remove();
  _current = null;
}

/// A short message under the header, away from the buttons at the bottom.
void showTopNotice(BuildContext context, String text, {VoidCallback? onUndo}) {
  hideTopNotice();
  late final OverlayEntry entry;
  void close() {
    if (_current == entry) hideTopNotice();
  }

  entry = OverlayEntry(
    builder: (_) => _TopNotice(
      text: text,
      onClose: close,
      onUndo: onUndo == null
          ? null
          : () {
              close();
              onUndo();
            },
    ),
  );
  _current = entry;
  Overlay.of(context, rootOverlay: true).insert(entry);
}

class _TopNotice extends StatefulWidget {
  final String text;
  final VoidCallback onClose;
  final VoidCallback? onUndo;
  const _TopNotice({required this.text, required this.onClose, this.onUndo});
  @override
  State<_TopNotice> createState() => _TopNoticeState();
}

class _TopNoticeState extends State<_TopNotice> {
  Timer? timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Screen reader users need longer to reach "Deshacer".
    timer ??= Timer(
      Duration(seconds: MediaQuery.accessibleNavigationOf(context) ? 10 : 3),
      widget.onClose,
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const color = Color(0xff20283a);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 58,
      left: 12,
      right: 12,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        builder: (_, shown, child) => Opacity(
          opacity: shown,
          child: Transform.translate(
            offset: Offset(0, -12 * (1 - shown)),
            child: child,
          ),
        ),
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: AppPalette.mint,
            elevation: 6,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 6, 2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.text,
                        style: const TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (widget.onUndo != null)
                      TextButton(
                        onPressed: widget.onUndo,
                        style: TextButton.styleFrom(foregroundColor: color),
                        child: const Text('Deshacer'),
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
