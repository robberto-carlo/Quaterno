import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'agenda.dart';
import 'design.dart';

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
    final p = MargenPalette.of(context);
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
                  label: days[i],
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
                  days[day - 1],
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
                      hour(s['start']),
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
                      color: courseColors(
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
                          '${hour(s['start'])} – ${hour(s['end'])}',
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

class ScheduleTimePicker extends StatefulWidget {
  final String label;
  final int initial;
  final bool allowEndOfDay;
  const ScheduleTimePicker({
    super.key,
    required this.label,
    required this.initial,
    required this.allowEndOfDay,
  });
  @override
  State<ScheduleTimePicker> createState() => _ScheduleTimePickerState();
}

class _ScheduleTimePickerState extends State<ScheduleTimePicker> {
  late int h = widget.initial ~/ 60;
  late int m = widget.initial % 60;
  late final hours = FixedExtentScrollController(initialItem: h);
  late final minutes = FixedExtentScrollController(initialItem: m);
  late final input = TextEditingController(text: hour(widget.initial));
  bool typing = false;
  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    input.dispose();
    super.dispose();
  }

  void toggle() {
    if (!typing) {
      input.text = hour(h * 60 + m);
    } else {
      final value = parseClassTime(
        input.text,
        allowEndOfDay: widget.allowEndOfDay,
      );
      if (value != null) {
        h = value ~/ 60;
        m = value % 60;
      }
      FocusScope.of(context).unfocus();
    }
    setState(() => typing = !typing);
    if (!typing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (hours.hasClients) hours.jumpToItem(h);
        if (minutes.hasClients) minutes.jumpToItem(m);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MargenPalette.of(context);
    final value = typing
        ? parseClassTime(input.text, allowEndOfDay: widget.allowEndOfDay)
        : h * 60 + m;
    Widget wheel(
      String label,
      FixedExtentScrollController controller,
      int count,
      ValueChanged<int> onChange,
    ) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: p.secondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(
            height: 170,
            child: CupertinoPicker(
              scrollController: controller,
              itemExtent: 42,
              diameterRatio: 1.3,
              selectionOverlay: const SizedBox.shrink(),
              onSelectedItemChanged: onChange,
              children: [
                for (int i = 0; i < count; i++)
                  Center(
                    child: Text(
                      i.toString().padLeft(2, '0'),
                      style: TextStyle(
                        color: p.text,
                        fontFamily: 'SpaceGrotesk',
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: TextStyle(
                  color: p.text,
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: typing ? 'Selector de hora' : 'Escribir hora',
              onPressed: toggle,
              icon: Icon(
                typing ? Icons.schedule_rounded : Icons.keyboard_outlined,
                color: p.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Formato de 24 horas',
          style: TextStyle(color: p.secondary, fontSize: 12),
        ),
        const SizedBox(height: 18),
        if (typing)
          TextField(
            key: const ValueKey('picker-time-input'),
            controller: input,
            autofocus: true,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.datetime,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
              LengthLimitingTextInputFormatter(5),
            ],
            style: TextStyle(
              color: p.text,
              fontFamily: 'SpaceGrotesk',
              fontSize: 30,
              fontWeight: FontWeight.w700,
            ),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'HH:mm'),
          )
        else
          Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 8,
                right: 8,
                top: 79,
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.tint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  wheel('Horas', hours, widget.allowEndOfDay ? 25 : 24, (i) {
                    setState(() {
                      h = i;
                      if (h == 24) m = 0;
                    });
                    if (h == 24 && minutes.hasClients) minutes.jumpToItem(0);
                  }),
                  Padding(
                    padding: const EdgeInsets.only(top: 81),
                    child: Text(
                      ':',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  wheel(
                    'Minutos',
                    minutes,
                    h == 24 ? 1 : 60,
                    (i) => setState(() => m = h == 24 ? 0 : i),
                  ),
                ],
              ),
            ],
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: value == null ? null : () => Navigator.pop(context, value),
          child: const Text('Elegir hora'),
        ),
      ],
    );
  }
}
