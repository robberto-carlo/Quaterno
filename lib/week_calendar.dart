import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'agenda.dart';
import 'design.dart';

/// A recurring weekly timetable; no calendar dates are inferred.
class WeekCalendar extends StatefulWidget {
  final List<Slot> slots;
  final DateTime? weekStart;
  final List<String> names;
  final Map<String, CoverStyle> styles;
  final bool editing;
  final ValueChanged<Slot> onOpen;
  final void Function(int day, int minute) onAdd;
  final void Function(Slot slot, int day, int minute) onMove;

  const WeekCalendar({
    super.key,
    required this.slots,
    this.weekStart,
    required this.names,
    this.styles = const {},
    required this.editing,
    required this.onOpen,
    required this.onAdd,
    required this.onMove,
  });

  @override
  State<WeekCalendar> createState() => _WeekCalendarState();
}

class _WeekCalendarState extends State<WeekCalendar> {
  static const hourHeight = 52.0;
  static const baseHeaderHeight = 58.0;
  static const railWidth = 44.0;
  static const dayLabels = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  final gridKey = GlobalKey();
  final viewportKey = GlobalKey();
  final horizontalKey = GlobalKey();
  Timer? edgeTimer;
  Offset? pointer;
  late final ScrollController vertical;
  final horizontal = ScrollController();
  double get gridHeight => 24 * hourHeight + 24;

  @override
  void initState() {
    super.initState();
    final first = widget.slots.isEmpty
        ? 480
        : widget.slots.map((s) => s['start'] as int).reduce(math.min);
    vertical = ScrollController(
      initialScrollOffset: math.max(0, first ~/ 60 - 1) * hourHeight,
    );
  }

  @override
  void dispose() {
    edgeTimer?.cancel();
    vertical.dispose();
    horizontal.dispose();
    super.dispose();
  }

  Rect? get visibleGrid {
    final verticalBox =
        viewportKey.currentContext?.findRenderObject() as RenderBox?;
    final horizontalBox =
        horizontalKey.currentContext?.findRenderObject() as RenderBox?;
    if (verticalBox == null || horizontalBox == null) return null;
    final a = verticalBox.localToGlobal(Offset.zero) & verticalBox.size;
    final b = horizontalBox.localToGlobal(Offset.zero) & horizontalBox.size;
    return a.intersect(b);
  }

  void updateDrag(DragUpdateDetails details) {
    pointer = details.globalPosition;
    edgeTimer ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
      final visible = visibleGrid;
      final pos = pointer;
      if (!mounted || pos == null || visible == null) return;
      void scroll(ScrollController c, double value, double low, double high) {
        if (!c.hasClients || value < low - 16 || value > high + 16) return;
        final delta = value < low + 30
            ? -10.0
            : value > high - 30
            ? 10.0
            : 0.0;
        if (delta != 0) {
          c.jumpTo((c.offset + delta).clamp(0.0, c.position.maxScrollExtent));
        }
      }

      scroll(horizontal, pos.dx, visible.left, visible.right);
      scroll(vertical, pos.dy, visible.top, visible.bottom);
    });
  }

  void endDrag() {
    edgeTimer?.cancel();
    edgeTimer = null;
    pointer = null;
  }

  void drop(Slot slot, Offset offset, double columnWidth, double cardHeight) {
    final grid = gridKey.currentContext?.findRenderObject() as RenderBox?;
    final visible = visibleGrid;
    if (grid == null || visible == null) return;
    final center =
        offset + Offset((columnWidth - 4) / 2, math.min(cardHeight / 2, 20));
    if (!visible.contains(center)) return;
    final origin = grid.globalToLocal(offset);
    final day = ((origin.dx + (columnWidth - 4) / 2) / columnWidth).floor() + 1;
    final minute = (origin.dy - 1) * 60 / hourHeight;
    final start = slot['start'] as int;
    final snapped = start + ((minute - start) / 15).round() * 15;
    widget.onMove(slot, day, snapped);
  }

  Widget block(Slot slot, double width, double height) {
    final colors = courseColors(
      slot['name'],
      index: widget.names.indexOf(slot['name']),
      style: widget.styles[slot['name']],
    );
    final palette = MargenPalette.of(context);
    final fill = palette.dark
        ? Color.lerp(colors[0], colors[1], .20)!
        : colors[0];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: colors[1], width: 3)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 3, 3, 2),
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context);
              final lineHeight = scale.scale(11) * 1.2;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (box.maxHeight >= lineHeight)
                    Text(
                      slot['name'],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff253044),
                        fontSize: 11,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (box.maxHeight >= lineHeight + scale.scale(10) * 1.2 + 2)
                    Text(
                      hour(slot['start']),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: const TextStyle(
                        color: Color(0xff253044),
                        fontSize: 10,
                        height: 1.12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (box.maxHeight >= lineHeight + scale.scale(10) * 2.4 + 2)
                    Text(
                      hour(slot['end']),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: const TextStyle(
                        color: Color(0xff253044),
                        fontSize: 10,
                        height: 1.12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget event(Slot slot, double columnWidth) {
    final duration = (slot['end'] as int) - (slot['start'] as int);
    final height = math.max(1.0, duration * hourHeight / 60 - 2);
    final width = columnWidth - 4;
    final label =
        "${slot['name']}, ${days[(slot['day'] as int) - 1]}, ${hour(slot['start'])} a ${hour(slot['end'])}";
    final card = SizedBox(
      width: width,
      height: height,
      child: block(slot, width, height),
    );
    Widget tile = Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: () => widget.onOpen(slot),
        child: Tooltip(message: label, child: card),
      ),
    );
    if (widget.editing) {
      tile = Draggable<Slot>(
        data: slot,
        maxSimultaneousDrags: 1,
        feedback: Material(type: MaterialType.transparency, child: card),
        childWhenDragging: Opacity(opacity: .3, child: card),
        onDragUpdate: updateDrag,
        onDragEnd: (details) {
          endDrag();
          drop(slot, details.offset, columnWidth, height);
        },
        child: tile,
      );
    }
    return Positioned(
      key: ValueKey('slot-${slot['day']}-${slot['start']}-${slot['name']}'),
      left: ((slot['day'] as int) - 1) * columnWidth + 2,
      top: (slot['start'] as int) * hourHeight / 60 + 1,
      width: width,
      height: height,
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = MargenPalette.of(context);
    final now = DateTime.now();
    final start = mondayOf(widget.weekStart ?? now);
    final today = start == mondayOf(now) ? now.weekday : 0;
    final headerHeight = math.max(
      baseHeaderHeight,
      MediaQuery.textScalerOf(context).scale(36) + 14,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: Column(
            children: [
              SizedBox(
                height: headerHeight,
                child: Center(
                  child: Text(
                    'Hora',
                    style: TextStyle(color: palette.secondary, fontSize: 11),
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: vertical,
                    builder: (context, _) => Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        for (int h = 0; h <= 24; h++)
                          Positioned(
                            top:
                                h * hourHeight +
                                2 -
                                (vertical.hasClients
                                    ? vertical.offset
                                    : vertical.initialScrollOffset),
                            left: 0,
                            right: 1,
                            child: Text(
                              hour(h * 60),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: palette.secondary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minWidth =
                  58.0 *
                  math.max(
                    1.0,
                    MediaQuery.textScalerOf(context).scale(11) / 11,
                  );
              final columnWidth = math.max(minWidth, constraints.maxWidth / 7);
              final width = columnWidth * 7;
              return SingleChildScrollView(
                key: horizontalKey,
                controller: horizontal,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: constraints.maxHeight,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          for (int i = 0; i < 7; i++)
                            SizedBox(
                              width: columnWidth,
                              height: headerHeight,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: i + 1 == today ? palette.tint : null,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        dayLabels[i],
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: i + 1 == today
                                              ? palette.accent
                                              : palette.secondary,
                                        ),
                                      ),
                                      Text(
                                        '${DateTime(start.year, start.month, start.day + i).day}',
                                        key: ValueKey('day-number-$i'),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: i + 1 == today
                                              ? palette.accent
                                              : palette.text,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      Expanded(
                        child: SizedBox(
                          key: viewportKey,
                          child: SingleChildScrollView(
                            controller: vertical,
                            child: SizedBox(
                              key: gridKey,
                              width: width,
                              height: gridHeight,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTapUp: (details) {
                                        final pos = details.localPosition;
                                        if (pos.dy >= 24 * hourHeight) return;
                                        final day =
                                            (pos.dx / columnWidth).floor() + 1;
                                        final min =
                                            (pos.dy * 60 / hourHeight / 15)
                                                .floor() *
                                            15;
                                        widget.onAdd(day, min);
                                      },
                                      child: CustomPaint(
                                        painter: _WeekLines(
                                          palette.border,
                                          columnWidth,
                                          hourHeight,
                                          today,
                                          palette.tint.withValues(alpha: .22),
                                        ),
                                      ),
                                    ),
                                  ),
                                  for (final slot in widget.slots)
                                    if ((slot['day'] as int) >= 1 &&
                                        (slot['day'] as int) <= 7 &&
                                        (slot['start'] as int) >= 0 &&
                                        (slot['end'] as int) <= 1440 &&
                                        (slot['end'] as int) >
                                            (slot['start'] as int))
                                      event(slot, columnWidth),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WeekLines extends CustomPainter {
  final Color line, todayTint;
  final double col, row;
  final int today;
  const _WeekLines(this.line, this.col, this.row, this.today, this.todayTint);
  @override
  void paint(Canvas canvas, Size size) {
    if (today >= 1 && today <= 7) {
      canvas.drawRect(
        Rect.fromLTWH((today - 1) * col, 0, col, 24 * row),
        Paint()..color = todayTint,
      );
    }
    final pen = Paint()
      ..color = line
      ..strokeWidth = .7;
    for (int d = 0; d <= 7; d++) {
      canvas.drawLine(Offset(d * col, 0), Offset(d * col, 24 * row), pen);
    }
    for (int h = 0; h <= 24; h++) {
      canvas.drawLine(Offset(0, h * row), Offset(7 * col, h * row), pen);
      if (h < 24) {
        final half = (h + .5) * row;
        for (double x = 0; x < 7 * col; x += 7) {
          canvas.drawLine(
            Offset(x, half),
            Offset(math.min(x + 3, 7 * col), half),
            pen,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_WeekLines old) =>
      old.line != line ||
      old.col != col ||
      old.row != row ||
      old.today != today ||
      old.todayTint != todayTint;
}
