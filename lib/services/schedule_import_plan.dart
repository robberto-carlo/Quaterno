import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/services/tec_schedule_parser.dart';
import 'package:quaterno/utils/date_time.dart';

String slotKey(Slot slot) => [
  slot['name'],
  slot['day'],
  slot['start'],
  slot['end'],
  slot['fromDate'],
  slot['toDate'],
].join('|');

List<Slot> _outsideReplacement(Slot existing, Slot incoming) {
  final from = DateTime.parse(incoming['fromDate'] as String);
  final to = DateTime.parse(incoming['toDate'] as String);
  final before = dateKey(DateTime(from.year, from.month, from.day - 1));
  final after = dateKey(DateTime(to.year, to.month, to.day + 1));
  final start = existing['fromDate'] as String?;
  final end = existing['toDate'] as String?;
  final pieces = <Slot>[];
  // Keep occurrences outside the replacement period, including historical photos.
  if (start == null || start.compareTo(before) <= 0) {
    final piece = {...existing, 'toDate': before};
    if (slotOccursInRange(piece)) pieces.add(piece);
  }
  if (end == null || end.compareTo(after) >= 0) {
    final piece = {...existing, 'fromDate': after};
    if (slotOccursInRange(piece)) pieces.add(piece);
  }
  return pieces;
}

class ScheduleImportPlan {
  final List<String> names;
  final List<Slot> accepted;
  final List<Slot> conflicts;
  final int duplicates;
  final List<Slot> resultingSlots;
  final Map<String, List<Slot>> conflictingClasses;
  const ScheduleImportPlan({
    required this.names,
    required this.accepted,
    required this.conflicts,
    required this.duplicates,
    required this.resultingSlots,
    required this.conflictingClasses,
  });
}

ScheduleImportPlan planScheduleImport(
  TecSchedule draft,
  List<String> existingNames,
  List<Slot> existing, {
  Set<String> replaceConflicts = const {},
}) {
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
  final result = [...existing];
  final conflictingClasses = <String, List<Slot>>{};
  var duplicates = 0;
  for (final original in draft.slots) {
    final slot = {...original, 'name': matchName(original['name'] as String)};
    final same = result.indexWhere((old) => isSameSlot(old, slot));
    if (same >= 0) {
      // Fills in what the saved class lacks; what the user wrote stays.
      result[same] = {
        for (final key in classDetailKeys) key: ?slot[key],
        ...result[same],
      };
      duplicates++;
      continue;
    }
    final overlapping = result.where((old) => slotsOverlap(old, slot)).toList();
    if (overlapping.isNotEmpty) {
      conflicts.add(slot);
      final key = slotKey(slot);
      conflictingClasses[key] = overlapping;
      if (!replaceConflicts.contains(key)) continue;
      for (final old in overlapping) {
        final remaining = _outsideReplacement(old, slot);
        result.remove(old);
        result.addAll(remaining);
        if (accepted.remove(old)) accepted.addAll(remaining);
      }
    }
    accepted.add(slot);
    result.add(slot);
  }
  return ScheduleImportPlan(
    names: names,
    accepted: accepted,
    conflicts: conflicts,
    duplicates: duplicates,
    resultingSlots: result,
    conflictingClasses: conflictingClasses,
  );
}
