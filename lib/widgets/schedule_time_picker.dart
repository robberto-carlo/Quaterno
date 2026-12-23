import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/date_time.dart';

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
  late final input = TextEditingController(text: formatTime(widget.initial));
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
      input.text = formatTime(h * 60 + m);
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
    final p = AppPalette.of(context);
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
