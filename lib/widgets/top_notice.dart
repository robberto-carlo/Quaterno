import 'dart:async';
import 'package:flutter/material.dart';
import 'package:quaterno/theme/app_palette.dart';

enum NoticeKind { success, warning, error }

OverlayEntry? _current;

void hideTopNotice() {
  _current?.remove();
  _current = null;
}

/// A floating pill at the top of the screen, away from the bottom buttons.
/// It leaves on its own; with [onUndo] it can also be swiped up.
void showTopNotice(
  BuildContext context,
  String text, {
  NoticeKind kind = NoticeKind.success,
  VoidCallback? onUndo,
}) {
  hideTopNotice();
  late final OverlayEntry entry;
  void close() {
    if (_current == entry) hideTopNotice();
  }

  entry = OverlayEntry(
    builder: (_) => _TopNotice(
      text: text,
      kind: kind,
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
  final NoticeKind kind;
  final VoidCallback onClose;
  final VoidCallback? onUndo;
  const _TopNotice({
    required this.text,
    required this.kind,
    required this.onClose,
    this.onUndo,
  });
  @override
  State<_TopNotice> createState() => _TopNoticeState();
}

class _TopNoticeState extends State<_TopNotice>
    with SingleTickerProviderStateMixin {
  late final entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final slide = CurvedAnimation(
    parent: entrance,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  late final badgePop = CurvedAnimation(
    parent: entrance,
    curve: const Interval(.35, 1, curve: Curves.easeOutBack),
  );
  Timer? timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (timer != null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 1;
    } else {
      entrance.forward();
    }
    // Screen reader users need longer to reach "Deshacer".
    final seconds = MediaQuery.accessibleNavigationOf(context)
        ? 10
        : widget.kind == NoticeKind.success
        ? 3
        : 5;
    timer = Timer(Duration(seconds: seconds), leave);
  }

  Future<void> leave() async {
    if (!MediaQuery.disableAnimationsOf(context)) await entrance.reverse();
    if (mounted) widget.onClose();
  }

  @override
  void dispose() {
    timer?.cancel();
    slide.dispose();
    badgePop.dispose();
    entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final (icon, color) = switch (widget.kind) {
      NoticeKind.success => (Icons.check_rounded, palette.success),
      NoticeKind.warning => (Icons.priority_high_rounded, palette.accent),
      NoticeKind.error => (Icons.close_rounded, palette.danger),
    };
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 6,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        // Only a notice with a button takes touches, so it never blocks another.
        child: IgnorePointer(
          ignoring: widget.onUndo == null,
          child: AnimatedBuilder(
            animation: entrance,
            builder: (_, child) => Opacity(
              opacity: entrance.value,
              child: Transform.translate(
                offset: Offset(0, -56 * (1 - slide.value)),
                child: child,
              ),
            ),
            child: Dismissible(
              key: const ValueKey('top-notice'),
              direction: DismissDirection.up,
              resizeDuration: null,
              onDismissed: (_) => widget.onClose(),
              child: Semantics(
                liveRegion: true,
                child: pill(palette, icon, color),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget pill(AppPalette palette, IconData icon, Color color) => Container(
    constraints: const BoxConstraints(minHeight: 48, maxWidth: 460),
    decoration: BoxDecoration(
      color: palette.surface,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: palette.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33101526),
          blurRadius: 24,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(9),
            child: ScaleTransition(
              scale: badgePop,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, size: 19, color: palette.surface),
              ),
            ),
          ),
          Flexible(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                2,
                10,
                widget.onUndo == null ? 20 : 4,
                10,
              ),
              child: Text(
                widget.text,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (widget.onUndo != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton(
                onPressed: widget.onUndo,
                style: TextButton.styleFrom(foregroundColor: palette.accent),
                child: const Text('Deshacer'),
              ),
            ),
        ],
      ),
    ),
  );
}
