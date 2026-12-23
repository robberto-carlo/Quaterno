import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/utils/date_time.dart';

class TecSchedule {
  final List<String> names;
  final List<Slot> slots;
  final List<String> unscheduled;
  const TecSchedule(this.names, this.slots, this.unscheduled);
}

final _dateRange = RegExp(
  r'(\d{2}[.\-/]\d{2}[.\-/]\d{4})\s*(?:-|–|al|a)\s*(\d{2}[.\-/]\d{2}[.\-/]\d{4})',
  caseSensitive: false,
);

final _dayPattern =
    r'(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|lun|mar|mi[eé]|jue|vie|s[aá]b|dom|lu|ma|mi|ju|vi|sa|do)';

final _timeRange = RegExp(
  '($_dayPattern(?:\\s*[,\\-/]\\s*$_dayPattern)*)\\s*'
  r'(\d{1,2}:\d{2})\s*(?:-|–|a)\s*(\d{1,2}:\d{2})',
  caseSensitive: false,
);

final _campusPlace = RegExp(
  r'^\s*[A-Z]{2,5}\s*\|\s*([^|\n]+?)\s*(?:\|\s*([^|\n]+?)\s*)?$',
  multiLine: true,
);

final _roomAfterBuilding = RegExp(
  r'^\s*((?:Aulas|Edificio)\s+\S+)\s+(\d[\w-]*)\s*$',
  multiLine: true,
);

final _building = RegExp(
  r'^\s*((?:Aulas|Edificio)\s+[^|\n]+?)\s*$',
  multiLine: true,
);

final _room = RegExp(r'^\s*Sal[oó]n:?\s+([^|\n]+?)\s*$', multiLine: true);

final _crn = RegExp(r'\bCRN:?\s*(\d+)');

/// Place and CRN as printed. Unconfirmed values are left out, never guessed.
Map<String, String> _details(String body, String place) {
  final both =
      _campusPlace.firstMatch(place) ?? _roomAfterBuilding.firstMatch(place);
  final values = {
    'crn': _crn.firstMatch(body)?.group(1),
    'building': both?.group(1) ?? _building.firstMatch(place)?.group(1),
    'room': both != null ? both.group(2) : _room.firstMatch(place)?.group(1),
  };
  return {
    for (final MapEntry(:key, :value) in values.entries)
      if (value != null && !value.toLowerCase().contains('por confirmar'))
        key: value,
  };
}

String _clean(String text) => text
    .replaceAll('\uFB01', 'fi')
    .replaceAll('\uFB02', 'fl')
    .replaceAll('\u00A0', ' ')
    .replaceAll('\r', '\n')
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .replaceAll(RegExp(r'\n\s*\n'), '\n')
    .trim();

DateTime? _date(String value) {
  final parts = value.split(RegExp(r'[.\-/]')).map(int.parse).toList();
  final d = DateTime(parts[2], parts[1], parts[0]);
  return d.day == parts[0] && d.month == parts[1] && d.year == parts[2]
      ? d
      : null;
}

int? _weekday(String value) {
  final normalized = value
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('á', 'a');
  if (normalized.startsWith('lu')) return 1;
  if (normalized.startsWith('ma')) return 2;
  if (normalized.startsWith('mi')) return 3;
  if (normalized.startsWith('ju')) return 4;
  if (normalized.startsWith('vi')) return 5;
  if (normalized.startsWith('sa')) return 6;
  if (normalized.startsWith('do')) return 7;
  return null;
}

/// Reads IRIS's course blocks and MiTec's visible detail rows. No dates or hours
/// are inferred when the PDF is incomplete or ambiguous.
TecSchedule parseTecSchedule(String raw) {
  final text = _clean(raw);
  final names = <String>{};
  final slots = <Slot>[];
  final unscheduled = <String>{};

  void add(
    String name,
    String body,
    RegExpMatch? dates,
    Map<String, String> details,
  ) {
    name = name.trim();
    if (name.isEmpty || name == '!' || name.length > 200) return;
    names.add(name);
    final from = dates == null ? null : _date(dates.group(1)!);
    final to = dates == null ? null : _date(dates.group(2)!);
    final times = _timeRange.allMatches(body).toList();
    if (from == null || to == null || to.isBefore(from) || times.isEmpty) {
      unscheduled.add(name);
      return;
    }
    var found = false;
    for (final time in times) {
      final start = parseClassTime(time.group(2)!);
      final end = parseClassTime(time.group(3)!, allowEndOfDay: true);
      if (start == null || end == null || start >= end) {
        unscheduled.add(name);
        continue;
      }
      for (final token in time.group(1)!.split(RegExp(r'[,\-/]'))) {
        final d = _weekday(token.trim());
        if (d == null) continue;
        final slot = <String, dynamic>{
          'name': name,
          'day': d,
          'start': start,
          'end': end,
          'fromDate': dateKey(from),
          'toDate': dateKey(to),
          ...details,
        };
        if (!slotOccursInRange(slot)) {
          unscheduled.add(name);
          continue;
        }
        if (!slots.any((old) => isSameSlot(old, slot))) slots.add(slot);
        found = true;
      }
    }
    if (!found) unscheduled.add(name);
  }

  final units = RegExp(
    r'Unidad de formaci[oó]n:\s*([A-Z0-9.-]+)\s*\n',
    caseSensitive: false,
  ).allMatches(text).toList();
  if (units.isNotEmpty &&
      RegExp(r'Mi horario', caseSensitive: false).hasMatch(text)) {
    for (var i = 0; i < units.length; i++) {
      final block = text.substring(
        units[i].end,
        i + 1 < units.length ? units[i + 1].start : text.length,
      );
      final lines = block.split('\n');
      final name = lines.first.trim();
      final body = lines.skip(1).join('\n');
      final ranges = _dateRange.allMatches(body).toList();
      final code = {'code': units[i].group(1)!};
      // IRIS places a date range after a group's day/time rows.
      if (ranges.length <= 1) {
        add(name, body, ranges.firstOrNull, {...code, ..._details(body, body)});
      } else {
        var cursor = 0;
        for (final (index, range) in ranges.indexed) {
          // The place is printed right after its own dates.
          final place = body.substring(
            range.end,
            index + 1 < ranges.length ? ranges[index + 1].start : body.length,
          );
          add(name, body.substring(cursor, range.start), range, {
            ...code,
            ..._details(body, place),
          });
          cursor = range.end;
        }
        if (_timeRange.hasMatch(body.substring(cursor))) unscheduled.add(name);
      }
    }
  } else {
    // MiTec's Detail view repeats a period/date range for each class row.
    final dates = _dateRange.allMatches(text).toList();
    final code = RegExp(
      r'^\s*([A-Z][A-Z0-9]+)\.\d{2,4}\s+([^\n]+)',
      multiLine: true,
    );
    for (var i = 0; i < dates.length; i++) {
      final block = text.substring(
        dates[i].end,
        i + 1 < dates.length ? dates[i + 1].start : text.length,
      );
      final match = code.firstMatch(block);
      if (match != null) {
        final body = block.substring(match.end);
        add(match.group(2)!, body, dates[i], {
          'code': match.group(1)!,
          ..._details(body, body),
        });
      }
    }
  }
  if (names.isEmpty) {
    throw const FormatException('No se reconoció un horario del Tec.');
  }
  return TecSchedule(names.toList(), slots, unscheduled.toList());
}
