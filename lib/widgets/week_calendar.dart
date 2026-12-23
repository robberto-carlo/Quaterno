import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/models/cover_style.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/date_time.dart';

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

  /// Replaced in tests.
  final DateTime Function() clock;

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
    this.clock = DateTime.now,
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
  Timer? minuteTimer;
  Offset? pointer;
  late final ScrollController vertical;
  final horizontal = ScrollController();
  // Room to scroll the last hours clear of the floating button.
  double get gridHeight => 24 * hourHeight + 88;

  @override
  void initState() {
    super.initState();
    final first = widget.slots.isEmpty
        ? 480
        : widget.slots.map((s) => s['start'] as int).reduce(math.min);
    vertical = ScrollController(
      initialScrollOffset: math.max(0, first ~/ 60 - 1) * hourHeight,
    );
    waitNextMinute();
  }

  /// Redraws when the next minute starts, so the current time line advances.
  void waitNextMinute() {
    minuteTimer = Timer(Duration(seconds: 60 - widget.clock().second), () {
      setState(() {});
      waitNextMinute();
    });
  }

  @override
  void dispose() {
    edgeTimer?.cancel();
    minuteTimer?.cancel();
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

  void drop(Slot slot, Offset offset, double columnWidth, Size card) {
    final grid = gridKey.currentContext?.findRenderObject() as RenderBox?;
    final visible = visibleGrid;
    if (grid == null || visible == null) return;
    final center =
        offset + Offset(card.width / 2, math.min(card.height / 2, 20));
    if (!visible.contains(center)) return;
    final origin = grid.globalToLocal(offset);
    final day = ((origin.dx + card.width / 2) / columnWidth).floor() + 1;
    final minute = (origin.dy - 1) * 60 / hourHeight;
    final start = slot['start'] as int;
    final snapped = start + ((minute - start) / 15).round() * 15;
    widget.onMove(slot, day, snapped);
  }

  Widget block(Slot slot, double width, double height) {
    final colors = coverColorsFor(
      slot['name'],
      index: widget.names.indexOf(slot['name']),
      style: widget.styles[slot['name']],
    );
    final scale = MediaQuery.textScalerOf(context);
    final (fill, ink, edge, spine) = classBlockColors(
      colors,
      AppPalette.of(context).dark,
    );
    final nameStyle = TextStyle(
      color: ink,
      fontSize: 11.5,
      height: 1.15,
      fontWeight: FontWeight.w800,
    );
    // Shrinks a little for the longest word, then abbreviates what still does
    // not fit: "Fundam. de program." reads better than a word cut in two.
    final base = DefaultTextStyle.of(context).style.merge(nameStyle);
    double measure(String value, double size) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: base.copyWith(fontSize: size),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scale,
      )..layout();
      final result = painter.width;
      painter.dispose();
      return result;
    }

    final available = width - 12.5;
    final words = (slot['name'] as String).split(' ');
    // One spare pixel: glyph widths round up at the smaller size.
    final nameSize =
        11.5 *
        ((available - 1) / measure(words.join('\n'), 11.5)).clamp(
          9.5 / 11.5,
          1.0,
        );
    final shortName = words
        .map((word) {
          var cut = word;
          while (cut.length > 2 && measure(cut, nameSize) > available) {
            final letters = cut.endsWith('.') ? cut.length - 2 : cut.length - 1;
            cut = '${cut.substring(0, letters)}.';
          }
          return cut;
        })
        .join(' ');
    // Text lines take whole pixels.
    final nameHeight = (scale.scale(nameSize) * 1.15).ceilToDouble();
    final row = scale.scale(10) * 1.25;
    // Only the subject and its hours; the place is one tap away.
    final hours = shortHours(slot);
    final space = height - 8 - nameHeight;
    // "10:30–12:30" takes two lines instead of shrinking.
    final split =
        space >= row * 2 &&
        measure(hours, 10) > available - (widget.editing ? 13 : 0);
    final foot = [
      if (split)
        ...hours.replaceFirst('–', '–\n').split('\n')
      else if (space >= row)
        hours,
    ];
    final free = height - 8 - row * foot.length;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: edge),
      ),
      // The spine of the subject's notebook.
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 3, 2, 3),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: spine, width: 3.5)),
        ),
        child: free < nameHeight
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Text(
                      shortName,
                      maxLines: (free / nameHeight).floor().clamp(1, 6),
                      overflow: TextOverflow.ellipsis,
                      style: nameStyle.copyWith(fontSize: nameSize),
                    ),
                  ),
                  for (final (i, value) in foot.indexed)
                    Padding(
                      // Leaves the corner to the drag grip.
                      padding: EdgeInsets.only(
                        right: widget.editing && i == foot.length - 1 ? 13 : 0,
                      ),
                      child: SizedBox(
                        height: row,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            value,
                            style: TextStyle(
                              color: ink,
                              fontSize: 10,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget event(Slot slot, double columnWidth, (int, int) position) {
    final (lane, lanes) = position;
    final duration = (slot['end'] as int) - (slot['start'] as int);
    final height = math.max(1.0, duration * hourHeight / 60 - 2);
    final width = (columnWidth - 4) / lanes - (lanes > 1 ? 1 : 0);
    final label = [
      "${slot['name']}, ${weekdayNames[(slot['day'] as int) - 1]}, ${formatTime(slot['start'])} a ${formatTime(slot['end'])}",
      ?placeLabel(slot),
    ].join(', ');
    final card = SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          block(slot, width, height),
          if (widget.editing && height >= 48)
            Positioned(
              right: 1,
              bottom: 2,
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 15,
                color: classBlockColors(
                  coverColorsFor(
                    slot['name'],
                    index: widget.names.indexOf(slot['name']),
                    style: widget.styles[slot['name']],
                  ),
                  AppPalette.of(context).dark,
                ).$2,
              ),
            ),
        ],
      ),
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
          drop(slot, details.offset, columnWidth, Size(width, height));
        },
        child: tile,
      );
    }
    return Positioned(
      key: ValueKey(
        'slot-${slot['day']}-${slot['start']}-${slot['name']}${lane == 0 ? '' : '-$lane'}',
      ),
      left:
          ((slot['day'] as int) - 1) * columnWidth +
          2 +
          lane * (columnWidth - 4) / lanes,
      top: (slot['start'] as int) * hourHeight / 60 + 1,
      width: width,
      height: height,
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final now = widget.clock();
    final start = mondayOf(widget.weekStart ?? now);
    final today = start == mondayOf(now) ? now.weekday : 0;
    final lanes = overlapLanes(widget.slots);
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
              SizedBox(height: headerHeight),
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
                            // Keeps the hours clear of blocks scrolled to the edge.
                            right: 9,
                            child: Text(
                              formatTime(h * 60),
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
                                          palette.tint.withValues(
                                            alpha: palette.dark ? .38 : .7,
                                          ),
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
                                      event(
                                        slot,
                                        columnWidth,
                                        lanes[slot] ?? (0, 1),
                                      ),
                                  if (today > 0)
                                    Positioned(
                                      key: const ValueKey('now-line'),
                                      left: (today - 1) * columnWidth,
                                      top:
                                          (now.hour * 60 + now.minute) *
                                              hourHeight /
                                              60 -
                                          _NowLine.height / 2,
                                      width: columnWidth,
                                      height: _NowLine.height,
                                      child: _NowLine(palette.accent),
                                    ),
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

/// Marks the current time across today's column, without catching taps.
class _NowLine extends StatelessWidget {
  static const height = 7.0;
  final Color color;
  const _NowLine(this.color);

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      alignment: Alignment.centerLeft,
      children: [
        Container(height: 1.5, color: color),
        Container(
          width: height,
          height: height,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ],
    ),
  );
}

/// Hour and day lines, with today's column tinted.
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
