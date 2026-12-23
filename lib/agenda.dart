typedef Slot = Map<String, dynamic>;

String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime mondayOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - date.weekday + 1);

bool activeOn(Slot slot, DateTime date) {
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
    return activeOn(slot, date);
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

bool sameSlot(Slot a, Slot b) => [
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
  return '$subjects ${subjects == 1 ? 'materia' : 'materias'} · $sessions ${sessions == 1 ? 'sesión semanal' : 'sesiones semanales'}';
}

String course(DateTime time, List<Slot> slots) {
  final min = time.hour * 60 + time.minute;
  final hits = slots
      .where(
        (s) =>
            s['day'] == time.weekday &&
            activeOn(s, time) &&
            s['start'] <= min &&
            min < s['end'],
      )
      .map((s) => s['name'])
      .toSet();
  return hits.length == 1 ? hits.first : '';
}

String hour(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
const days = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
const months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
String day(DateTime t) =>
    '${days[t.weekday - 1]} ${t.day} de ${months[t.month - 1]}${t.year == DateTime.now().year ? '' : ' de ${t.year}'}';

/// Returns a duration-preserving move, or null if it crosses midnight or a class.
Slot? movedSlot(Slot old, int day, int start, List<Slot> slots) {
  final end = start + (old['end'] as int) - (old['start'] as int);
  if (day < 1 || day > 7 || start < 0 || end > 1440 || end <= start) {
    return null;
  }
  final candidate = {...old, 'day': day, 'start': start, 'end': end};
  if (!slotOccursInRange(candidate) ||
      slots.any((s) => !identical(s, old) && slotsOverlap(s, candidate))) {
    return null;
  }
  return candidate;
}

/// Accepts HH:mm or compact 3/4-digit input. 24:00 is only an end time.
int? parseClassTime(String input, {bool allowEndOfDay = false}) {
  final value = input.trim();
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
  int? h, m;
  if (match != null) {
    h = int.tryParse(match.group(1)!);
    m = int.tryParse(match.group(2)!);
  } else if (RegExp(r'^\d{3,4}$').hasMatch(value)) {
    h = int.tryParse(value.substring(0, value.length - 2));
    m = int.tryParse(value.substring(value.length - 2));
  }
  if (h == null || m == null || m >= 60 || h > 24) return null;
  if (h == 24) return allowEndOfDay && m == 0 ? 1440 : null;
  return h * 60 + m;
}
