import 'package:quaterno/utils/count_label.dart';
import 'package:quaterno/utils/date_time.dart';

typedef Slot = Map<String, dynamic>;

bool isActiveOn(Slot slot, DateTime date) {
  final key = dateKey(date);
  final from = slot['fromDate'] as String?;
  final to = slot['toDate'] as String?;
  return (from == null || key.compareTo(from) >= 0) &&
      (to == null || key.compareTo(to) <= 0);
}

List<Slot> slotsForWeek(List<Slot> slots, DateTime week) {
  final monday = mondayOf(week);
  return slots.where((slot) {
    final date = DateTime(
      monday.year,
      monday.month,
      monday.day + (slot['day'] as int) - 1,
    );
    return isActiveOn(slot, date);
  }).toList();
}

bool slotOccursInRange(Slot slot) {
  final from = slot['fromDate'] as String?;
  final to = slot['toDate'] as String?;
  if (from == null || to == null) return true;
  final first = DateTime.parse(from);
  final next = DateTime(
    first.year,
    first.month,
    first.day + ((slot['day'] as int) - first.weekday + 7) % 7,
  );
  return dateKey(next).compareTo(to) <= 0;
}

/// Ends the classes of [names] on [today], keeping the weeks already taught.
List<Slot> endClasses(List<Slot> slots, Set<String> names, DateTime today) {
  final last = dateKey(today);
  return [
    for (final s in slots)
      if (!names.contains(s['name']))
        s
      else if ((s['fromDate'] as String? ?? '').compareTo(last) <= 0)
        if (s['toDate'] != null && (s['toDate'] as String).compareTo(last) <= 0)
          s
        else if (slotOccursInRange({...s, 'toDate': last}))
          {...s, 'toDate': last},
  ];
}

bool slotsOverlap(Slot a, Slot b) {
  if (a['day'] != b['day'] ||
      a['start'] >= b['end'] ||
      b['start'] >= a['end']) {
    return false;
  }
  final starts = [
    a['fromDate'] as String?,
    b['fromDate'] as String?,
  ].whereType<String>().toList()..sort();
  final ends = [
    a['toDate'] as String?,
    b['toDate'] as String?,
  ].whereType<String>().toList()..sort();
  return slotOccursInRange({
    'day': a['day'],
    if (starts.isNotEmpty) 'fromDate': starts.last,
    if (ends.isNotEmpty) 'toDate': ends.first,
  });
}

bool isSameSlot(Slot a, Slot b) => [
  'name',
  'day',
  'start',
  'end',
  'fromDate',
  'toDate',
].every((key) => a[key] == b[key]);

String weeklyScheduleSummary(List<Slot> slots) {
  final subjects = slots.map((slot) => slot['name']).toSet().length;
  final sessions = slots.length;
  return '${countLabel(subjects, 'materia', 'materias')} · ${countLabel(sessions, 'sesión semanal', 'sesiones semanales')}';
}

String subjectAt(DateTime time, List<Slot> slots) {
  final min = time.hour * 60 + time.minute;
  final hits = slots
      .where(
        (s) =>
            s['day'] == time.weekday &&
            isActiveOn(s, time) &&
            s['start'] <= min &&
            min < s['end'],
      )
      .map((s) => s['name'])
      .toSet();
  return hits.length == 1 ? hits.first : '';
}

/// Keeps the duration and stays inside the week and the day. Null only when the
/// class's own dates never include that weekday.
Slot? movedSlot(Slot old, int day, int start) {
  final length = (old['end'] as int) - (old['start'] as int);
  final begin = start.clamp(0, 1440 - length);
  final moved = {
    ...old,
    'day': day.clamp(1, 7),
    'start': begin,
    'end': begin + length,
  };
  return slotOccursInRange(moved) ? moved : null;
}

/// Moves a class in all its weeks: the same session may be stored once per
/// period, and those copies follow the one that was dragged.
List<Slot>? moveSession(Slot old, int day, int start, List<Slot> slots) {
  final moved = movedSlot(old, day, start);
  if (moved == null) return null;
  return [
    for (final s in slots)
      if (identical(s, old))
        moved
      else if (['name', 'day', 'start', 'end'].every((k) => s[k] == old[k]) &&
          !slotsOverlap(s, old))
        movedSlot(s, day, start) ?? s
      else
        s,
  ]..sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
}

/// Side-by-side position of each class among those sharing its hours.
Map<Slot, (int lane, int lanes)> overlapLanes(List<Slot> slots) {
  final result = Map<Slot, (int, int)>.identity();
  final ordered = [...slots]
    ..sort((a, b) {
      final day = (a['day'] as int).compareTo(b['day'] as int);
      return day == 0 ? (a['start'] as int).compareTo(b['start'] as int) : day;
    });
  var group = <Slot, int>{};
  var laneEnds = <int>[];
  int? day;
  void close() {
    for (final entry in group.entries) {
      result[entry.key] = (entry.value, laneEnds.length);
    }
    group = Map.identity();
    laneEnds = [];
  }

  group = Map.identity();
  for (final slot in ordered) {
    final start = slot['start'] as int;
    if (slot['day'] != day || laneEnds.every((end) => end <= start)) close();
    day = slot['day'] as int;
    var lane = laneEnds.indexWhere((end) => end <= start);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(0);
    }
    laneEnds[lane] = slot['end'] as int;
    group[slot] = lane;
  }
  close();
  return result;
}

/// Optional data of a class; they never decide which photos belong to it.
const classDetailKeys = ['code', 'crn', 'building', 'room'];

/// "Aulas IV, salón 417", or null when the class has no place.
String? placeLabel(Slot slot) {
  final building = slot['building'] as String?, room = slot['room'] as String?;
  if (room == null) return building;
  return building == null ? 'Salón $room' : '$building, salón $room';
}

/// Compact hours for narrow blocks: 7:30–9.
String shortHours(Slot slot) {
  String short(int minutes) => minutes % 60 == 0
      ? '${minutes ~/ 60}'
      : '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
  return '${short(slot['start'])}–${short(slot['end'])}';
}

/// Day of the class that is running or comes next; null once its dates end.
DateTime? nextSession(Slot slot, DateTime now) {
  final from = slot['fromDate'] as String?;
  var first = DateTime(now.year, now.month, now.day);
  if (now.hour * 60 + now.minute >= (slot['end'] as int)) {
    first = DateTime(first.year, first.month, first.day + 1);
  }
  if (from != null && DateTime.parse(from).isAfter(first)) {
    first = DateTime.parse(from);
  }
  final date = DateTime(
    first.year,
    first.month,
    first.day + ((slot['day'] as int) - first.weekday + 7) % 7,
  );
  return isActiveOn(slot, date) ? date : null;
}
