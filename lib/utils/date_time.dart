String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime mondayOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - date.weekday + 1);

String semesterName(DateTime day) =>
    '${day.month < 8 ? 'Ene–Jun' : 'Ago–Dic'} ${day.year}';

String formatTime(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

const weekdayNames = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

const monthNames = [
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

String formatDay(DateTime t) =>
    '${weekdayNames[t.weekday - 1]} ${t.day} de ${monthNames[t.month - 1]}${t.year == DateTime.now().year ? '' : ' de ${t.year}'}';

String durationLabel(int minutes) => [
  if (minutes >= 60) '${minutes ~/ 60} h',
  if (minutes % 60 > 0) '${minutes % 60} min',
].join(' ');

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
