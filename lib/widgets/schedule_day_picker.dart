import 'package:flutter/material.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/models/cover_style.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/date_time.dart';
import 'package:quaterno/utils/touch_feedback.dart';

class ScheduleDayPicker extends StatefulWidget {
  final List<int> initial;
  final List<Slot> slots;
  final List<String> names;
  final Map<String, CoverStyle> styles;
  const ScheduleDayPicker({
    super.key,
    required this.initial,
    required this.slots,
    required this.names,
    this.styles = const {},
  });
  @override
  State<ScheduleDayPicker> createState() => _ScheduleDayPickerState();
}

class _ScheduleDayPickerState extends State<ScheduleDayPicker> {
  late final selected = widget.initial.toSet();
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final chosen = selected.toList()..sort();
    List<Slot> agenda(int day) =>
        widget.slots.where((s) => s['day'] == day).toList()
          ..sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Elegir días',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: p.text,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Toca un día para elegirlo o quitarlo',
          style: TextStyle(color: p.secondary, fontSize: 13),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            for (int i = 0; i < 7; i++)
              Expanded(
                child: Semantics(
                  key: ValueKey('class-day-$i'),
                  label: weekdayNames[i],
                  button: true,
                  selected: selected.contains(i + 1),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      touchFeedback();
                      setState(() {
                        if (!selected.remove(i + 1)) selected.add(i + 1);
                      });
                    },
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          height: 40,
                          width: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected.contains(i + 1)
                                ? p.accent
                                : p.background,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            [
                              'Lun',
                              'Mar',
                              'Mié',
                              'Jue',
                              'Vie',
                              'Sáb',
                              'Dom',
                            ][i],
                            style: TextStyle(
                              color: selected.contains(i + 1)
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : p.text,
                              fontFamily: 'SpaceGrotesk',
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.slots.any((s) => s['day'] == i + 1)
                                ? p.accent
                                : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        for (final day in chosen) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  weekdayNames[day - 1],
                  style: TextStyle(
                    color: p.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              Text(switch (agenda(day).length) {
                0 => 'Día libre',
                1 => '1 clase',
                final count => '$count clases',
              }, style: TextStyle(color: p.secondary, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          for (final s in agenda(day))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 50,
                    child: Text(
                      formatTime(s['start']),
                      style: TextStyle(
                        fontFamily: 'SpaceGrotesk',
                        color: p.secondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Container(
                    width: 3,
                    height: 38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: coverColorsFor(
                        s['name'],
                        index: widget.names.indexOf(s['name']),
                        style: widget.styles[s['name']],
                      )[1],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s['name'],
                          style: TextStyle(
                            color: p.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${formatTime(s['start'])} – ${formatTime(s['end'])}',
                          style: TextStyle(color: p.secondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: chosen.isEmpty
              ? null
              : () => Navigator.pop(context, chosen),
          child: Text(switch (chosen.length) {
            0 => 'Elige al menos un día',
            1 => 'Elegir día',
            final count => 'Elegir $count días',
          }),
        ),
      ],
    );
  }
}
