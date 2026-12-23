import 'agenda.dart';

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

  void add(String name, String body, RegExpMatch? dates) {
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
        };
        if (!slotOccursInRange(slot)) {
          unscheduled.add(name);
          continue;
        }
        if (!slots.any((old) => sameSlot(old, slot))) slots.add(slot);
        found = true;
      }
    }
    if (!found) unscheduled.add(name);
  }

  final units = RegExp(
    r'Unidad de formaci[oó]n:\s*[A-Z0-9.-]+\s*\n',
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
      // IRIS places a date range after a group's day/time rows.
      if (ranges.length <= 1) {
        add(name, body, ranges.firstOrNull);
      } else {
        var cursor = 0;
        for (final range in ranges) {
          add(name, body.substring(cursor, range.start), range);
          cursor = range.end;
        }
        if (_timeRange.hasMatch(body.substring(cursor))) unscheduled.add(name);
      }
    }
  } else {
    // MiTec's Detail view repeats a period/date range for each class row.
    final dates = _dateRange.allMatches(text).toList();
    final code = RegExp(
      r'^\s*[A-Z][A-Z0-9]+\.\d{2,4}\s+([^\n]+)',
      multiLine: true,
    );
    for (var i = 0; i < dates.length; i++) {
      final block = text.substring(
        dates[i].end,
        i + 1 < dates.length ? dates[i + 1].start : text.length,
      );
      final match = code.firstMatch(block);
      if (match != null) {
        add(match.group(1)!, block.substring(match.end), dates[i]);
      }
    }
  }
  if (names.isEmpty) {
    throw const FormatException('No se reconoció un horario del Tec.');
  }
  return TecSchedule(names.toList(), slots, unscheduled.toList());
}

class ScheduleImportPlan {
  final List<String> names;
  final List<Slot> accepted;
  final List<Slot> conflicts;
  final int duplicates;
  const ScheduleImportPlan(
    this.names,
    this.accepted,
    this.conflicts,
    this.duplicates,
  );
}

ScheduleImportPlan planScheduleImport(
  TecSchedule draft,
  List<String> existingNames,
  List<Slot> existing,
) {
  final names = [...existingNames];
  String matchName(String name) {
    final same = names
        .where((n) => n.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (same != null) return same;
    names.add(name);
    return name;
  }

  for (final name in draft.names) {
    matchName(name);
  }
  final accepted = <Slot>[], conflicts = <Slot>[];
  var duplicates = 0;
  for (final original in draft.slots) {
    final slot = {...original, 'name': matchName(original['name'] as String)};
    final combined = [...existing, ...accepted];
    if (combined.any((old) => sameSlot(old, slot))) {
      duplicates++;
    } else if (combined.any((old) => slotsOverlap(old, slot))) {
      conflicts.add(slot);
    } else {
      accepted.add(slot);
    }
  }
  return ScheduleImportPlan(names, accepted, conflicts, duplicates);
}
