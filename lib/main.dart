import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'agenda.dart';
import 'design.dart';
import 'week_calendar.dart';
import 'startup.dart';
import 'tec_schedule.dart';
import 'schedule_pickers.dart';
import 'cover_picker.dart';
import 'photos.dart';

const channel = MethodChannel('margen');
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL-Manrope.txt');
    yield LicenseEntryWithLineBreaks(['Manrope'], text);
    yield LicenseEntryWithLineBreaks([
      'SpaceGrotesk',
    ], await rootBundle.loadString('assets/fonts/OFL-SpaceGrotesk.txt'));
  });
  runApp(
    MargenApp(
      entranceReady: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
    ),
  );
}

class MargenApp extends StatefulWidget {
  const MargenApp({super.key, this.entranceReady});
  final Future<void>? entranceReady;
  @override
  State<MargenApp> createState() => _MargenAppState();
}

class _MargenAppState extends State<MargenApp> {
  ThemeMode mode = ThemeMode.system;
  bool userChanged = false;

  @override
  void initState() {
    super.initState();
    restoreTheme();
  }

  Future<void> restoreTheme() async {
    try {
      final saved = await channel.invokeMethod<String>('getTheme');
      if (mounted && !userChanged && (saved == 'paper' || saved == 'ink')) {
        setState(
          () => mode = saved == 'ink' ? ThemeMode.dark : ThemeMode.light,
        );
      }
    } catch (_) {}
  }

  void toggleTheme(bool dark) {
    userChanged = true;
    setState(() => mode = dark ? ThemeMode.light : ThemeMode.dark);
    channel
        .invokeMethod<void>('setTheme', dark ? 'paper' : 'ink')
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Quaterno',
    debugShowCheckedModeBanner: false,
    locale: const Locale('es'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('es'), Locale('en')],
    theme: margenTheme(),
    darkTheme: margenTheme(dark: true),
    themeMode: mode,
    home: Album(
      onToggleTheme: toggleTheme,
      entranceReady: widget.entranceReady,
    ),
  );
}

class Album extends StatefulWidget {
  final ValueChanged<bool>? onToggleTheme;
  final Future<void>? entranceReady;
  const Album({super.key, this.onToggleTheme, this.entranceReady});
  @override
  State<Album> createState() => _AlbumState();
}

class _AlbumState extends State<Album> with WidgetsBindingObserver {
  MargenPalette get palette => MargenPalette.of(context);
  Color get ink => palette.text;
  Color get muted => palette.secondary;
  Color get blue => palette.accent;
  Color get paper => palette.background;
  Color get line => palette.border;
  List<String> names = [];
  List<Slot> slots = [];
  Map<String, CoverStyle> styles = {};
  List<Map> items = [];
  final thumbnails = ThumbnailCache(channel);
  int tab = 0, access = 0, remaining = 0;
  bool editingSchedule = false, movingClass = false;
  bool importingSchedule = false;
  DateTime calendarWeek = mondayOf(DateTime.now());
  DateTime lastCurrentWeek = mondayOf(DateTime.now());
  bool initialized = false;
  bool starting = true;
  bool brandFinished = false;
  bool busy = false, active = true, again = false;
  String? view, warning;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      final current = mondayOf(DateTime.now());
      if (calendarWeek == lastCurrentWeek && current != lastCurrentWeek) {
        setState(() => calendarWeek = current);
      }
      lastCurrentWeek = current;
      active = true;
      if (busy) {
        again = true;
      } else {
        sync();
      }
    }
    if (s == AppLifecycleState.paused) {
      active = false;
      setState(() => items = []);
    }
  }

  Future<void> sync([String? action, String? target]) async {
    if (busy) {
      again = true;
      return;
    }
    setState(() {
      busy = true;
      warning = null;
    });
    try {
      if (!initialized) {
        final settings = jsonDecode(await channel.invokeMethod('settings'));
        if (!mounted) return;
        names = List<String>.from(settings['names'] ?? []);
        slots = List<Slot>.from(settings['slots'] ?? []);
        final rawStyles = settings['covers'];
        if (rawStyles is Map) {
          styles = {
            for (final n in names)
              if (rawStyles[n] is Map) n: CoverStyle.fromJson(rawStyles[n]),
          };
        }
        setState(() => initialized = true);
      }
      if (action != null) await channel.invokeMethod(action, target);
      do {
        again = false;
        final data = await channel.invokeMethod('scan', {'slots': slots});
        if (!mounted || !active) break;

        access = data['access'];
        remaining = data['remaining'];
        items = List<Map>.from(data['items'])
          ..sort((a, b) => b['time'].compareTo(a['time']));
        thumbnails.retain(items.map(photoKey).toSet());
        if (starting) {
          // Decode only the first visible photos while the entrance plays.
          final first = [
            ...items.where((p) => p['state'] == 1).take(3),
            ...items.where((p) => p['state'] == 2).take(4),
          ];
          for (final p in first) {
            unawaited(warmThumbnail(p));
          }
        }
        if (data['errors'] > 0) warning = 'Algunas fotos no se pudieron abrir.';
        setState(() => starting = false);
        if (remaining > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      } while (mounted &&
          active &&
          (remaining > 0 || again) &&
          warning == null);
    } catch (_) {
      warning = 'No se pudo abrir la galería. Inténtalo de nuevo.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        starting = false;
        if (warning != null) brandFinished = true;
      });
    }
  }

  Future<void> warmThumbnail(Map p) async {
    final bytes = await thumbnails.get(photoKey(p));
    if (bytes != null && mounted && active) {
      await precacheImage(MemoryImage(bytes), context, onError: (_, _) {});
    }
  }

  Photo photo(Map p, {bool large = false}) => Photo(
    p['src'],
    key: ValueKey(photoKey(p)),
    version: p['version'] as int? ?? 0,
    cache: thumbnails,
    large: large,
  );

  DateTime date(Map p) => DateTime.fromMillisecondsSinceEpoch(p['time']);
  String subject(Map p) => p['fixed']
      ? p['tag']
      : p['time'] == 0
      ? ''
      : (p['suggested'] as String? ?? course(date(p), slots));
  String label(String name) => name.isEmpty ? 'Sin materia' : name;
  Widget title(String value, [double size = 34]) => Text(
    value,
    style: TextStyle(
      color: ink,
      fontFamily: 'SpaceGrotesk',
      fontWeight: FontWeight.w600,
      fontSize: size,
      height: 1.13,
      letterSpacing: -size * .018,
    ),
  );
  Widget note(String text) =>
      Text(text, style: TextStyle(fontSize: 14, height: 1.45, color: muted));
  Widget tap(
    String text,
    VoidCallback? onTap, {
    IconData? icon,
    bool primary = false,
  }) => PressButton(text, onTap, icon: icon, primary: primary);

  Widget action(IconData icon, String name, VoidCallback? onTap) => IconButton(
    tooltip: name,
    onPressed: onTap == null
        ? null
        : () {
            touchFeedback();
            onTap();
          },
    icon: Icon(icon, color: onTap == null ? muted : ink, size: 23),
    style: IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.all(10),
      shape: const CircleBorder(),
    ),
  );
  Future<T?> sheet<T>(Widget Function(StateSetter) render) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: palette.surface,
        showDragHandle: true,
        builder: (ctx) => StatefulBuilder(
          builder: (_, update) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              4,
              24,
              32 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: render(update),
          ),
        ),
      );
  String settingsJson(
    List<String> updatedNames,
    List<Slot> updatedSlots, [
    Map<String, CoverStyle>? updatedStyles,
  ]) => jsonEncode({
    'names': updatedNames,
    'slots': updatedSlots,
    'covers': (updatedStyles ?? styles).map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
  });
  List<Color> subjectColors(String name) =>
      courseColors(name, index: names.indexOf(name), style: styles[name]);

  Future<String?> createName([String? old]) async {
    String draft = old ?? '';
    CoverStyle? cover = styles[old];
    bool coverChanged = false;
    final name = await sheet<String>((update) {
      final valid =
          draft.isNotEmpty &&
          draft != '!' &&
          !names.any((n) => n != old && n.toLowerCase() == draft.toLowerCase());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: title(
                  old == null ? 'Nueva materia' : 'Editar materia',
                  27,
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: muted),
              ),
            ],
          ),
          Center(
            child: SizedBox(
              width: 140,
              child: NotebookCover(
                draft.isEmpty ? 'Quaterno' : draft,
                colorIndex: old == null ? names.length : names.indexOf(old),
                style: cover,
              ),
            ),
          ),
          Center(
            child: TextButton.icon(
              key: const ValueKey('choose-cover'),
              onPressed: () async {
                final selected = await sheet<CoverChoice>(
                  (_) => CoverPicker(
                    name: draft.isEmpty ? 'Quaterno' : draft,
                    index: old == null ? names.length : names.indexOf(old),
                    initial: cover,
                    pickPhoto: () =>
                        channel.invokeMethod<Uint8List>('pickCover'),
                  ),
                );
                if (selected != null && mounted) {
                  update(() {
                    cover = selected.style;
                    coverChanged = true;
                  });
                }
              },
              icon: Icon(Icons.collections_outlined, size: 18, color: blue),
              label: Text(
                'Cambiar portada',
                style: TextStyle(color: blue, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('subject-name'),
            initialValue: draft,
            maxLength: 32,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => update(() => draft = v.trim()),
            decoration: const InputDecoration(
              labelText: 'Nombre de la materia',
              hintText: 'Ej. Álgebra lineal',
            ),
          ),
          tap(
            old == null ? 'Crear materia' : 'Guardar cambios',
            valid && (draft != old || coverChanged)
                ? () => Navigator.pop(context, draft)
                : null,
            primary: true,
          ),
        ],
      );
    });
    if (name == null || !mounted) return null;
    final updatedStyles = {...styles};
    if (old != null) updatedStyles.remove(old);
    if (cover != null) updatedStyles[name] = cover!;
    if (old == null) {
      final updatedNames = [...names, name];
      try {
        await channel.invokeMethod(
          'save',
          settingsJson(updatedNames, slots, updatedStyles),
        );
        if (!mounted) return null;
        setState(() {
          names = updatedNames;
          styles = updatedStyles;
        });
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No se pudo crear la materia. Inténtalo de nuevo.'),
            ),
          );
        }
        return null;
      }
    } else {
      final updatedNames = names.map((n) => n == old ? name : n).toList();
      final updatedSlots = slots
          .map(
            (s) => s['name'] == old ? <String, dynamic>{...s, 'name': name} : s,
          )
          .toList();
      try {
        if (name == old) {
          await channel.invokeMethod(
            'save',
            settingsJson(updatedNames, updatedSlots, updatedStyles),
          );
        } else {
          await channel.invokeMethod('rename', {
            'old': old,
            'name': name,
            'settings': settingsJson(updatedNames, updatedSlots, updatedStyles),
          });
        }
        if (!mounted) return null;
        setState(() {
          names = updatedNames;
          slots = updatedSlots;
          styles = updatedStyles;
          if (view == old) view = name;
          items = items
              .map(
                (p) => p['fixed'] == true && p['tag'] == old
                    ? {...p, 'tag': name}
                    : p,
              )
              .toList();
        });
        await sync();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo editar la materia. Inténtalo de nuevo.',
              ),
            ),
          );
        }
        return null;
      }
    }
    return name;
  }

  Future<void> addSchedule() async {
    if (importingSchedule) return;
    final choice = await sheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: title('Agregar al horario', 26)),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          scheduleOption(
            Icons.edit_calendar_outlined,
            'Crear clase manual',
            'Elige materia, día y hora',
            () => Navigator.pop(context, 'manual'),
          ),
          const SizedBox(height: 10),
          scheduleOption(
            Icons.file_upload_outlined,
            'Importar horario del Tec',
            'PDF de IRIS · Descargar horario',
            () => Navigator.pop(context, 'import'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'manual') await schedule();
    if (choice == 'import') await importTecSchedule();
  }

  Future<void> importTecSchedule() async {
    if (importingSchedule) return;
    setState(() => importingSchedule = true);
    try {
      final picked = await channel.invokeMapMethod<String, dynamic>(
        'pickSchedule',
      );
      if (picked == null || !mounted) return;
      final draft = parseTecSchedule(picked['text'] as String);
      final replaceChoices = <String>{};
      final confirmed = await sheet<bool>((update) {
        final plan = planScheduleImport(
          draft,
          names,
          slots,
          replaceConflicts: replaceChoices,
        );
        final remainingConflicts = plan.conflicts
            .where((s) => !replaceChoices.contains(slotKey(s)))
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title('Revisar horario', 26),
            const SizedBox(height: 8),
            note(
              '${draft.names.length} ${draft.names.length == 1 ? 'materia' : 'materias'} · ${draft.slots.length} sesiones detectadas',
            ),
            note(
              '${plan.accepted.length} para agregar · $remainingConflicts conflictos conservados',
            ),
            if (picked['ocr'] == true)
              note(
                'El PDF se leyó desde una imagen. Comprueba los días y las horas.',
              ),
            const SizedBox(height: 12),
            if (plan.conflicts.isNotEmpty) ...[
              Text(
                'Conflictos',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                ),
              ),
              note(
                'Conserva la clase anterior o usa la nueva solo durante sus fechas. Las fotos y materias quedan intactas.',
              ),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => update(replaceChoices.clear),
                      child: const Text('Conservar todas'),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => update(
                        () =>
                            replaceChoices.addAll(plan.conflicts.map(slotKey)),
                      ),
                      child: const Text('Usar nuevas'),
                    ),
                  ),
                ],
              ),
              for (final slot in plan.conflicts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: surface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nueva: ${slot['name']}',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        note(
                          '${days[(slot['day'] as int) - 1]} · ${hour(slot['start'])}–${hour(slot['end'])}\n${slot['fromDate']} a ${slot['toDate']}',
                        ),
                        const SizedBox(height: 8),
                        for (final previous
                            in plan.conflictingClasses[slotKey(slot)] ??
                                <Slot>[])
                          note(
                            'Anterior: ${previous['name']} · ${hour(previous['start'])}–${hour(previous['end'])}',
                          ),
                        const SizedBox(height: 10),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Anterior'),
                            ),
                            ButtonSegment(value: true, label: Text('Nueva')),
                          ],
                          selected: {replaceChoices.contains(slotKey(slot))},
                          onSelectionChanged: (selection) => update(() {
                            if (selection.first) {
                              replaceChoices.add(slotKey(slot));
                            } else {
                              replaceChoices.remove(slotKey(slot));
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            for (final name in draft.names) ...[
              Text(
                name,
                style: TextStyle(color: ink, fontWeight: FontWeight.w800),
              ),
              if (draft.unscheduled.contains(name))
                note(
                  draft.slots.any((s) => s['name'] == name)
                      ? 'Algunas sesiones no tienen horario confirmado; no se agregarán.'
                      : 'Sin horario confirmado en el PDF. Solo se crea la materia.',
                ),
              for (final slot in draft.slots.where((s) => s['name'] == name))
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: note(
                    '${days[(slot['day'] as int) - 1]} · ${hour(slot['start'])}–${hour(slot['end'])}\n${slot['fromDate']} a ${slot['toDate']}',
                  ),
                ),
              const SizedBox(height: 12),
            ],
            if (plan.duplicates > 0)
              note(
                '${plan.duplicates} bloques ya existentes; no se duplicarán.',
              ),
            const SizedBox(height: 16),
            tap(
              'Importar horario',
              () => Navigator.pop(context, true),
              primary: true,
            ),
            const SizedBox(height: 8),
            tap('Cancelar', () => Navigator.pop(context, false)),
          ],
        );
      });
      if (confirmed != true || !mounted) return;
      final plan = planScheduleImport(
        draft,
        names,
        slots,
        replaceConflicts: replaceChoices,
      );
      final updated = plan.resultingSlots;
      try {
        await channel.invokeMethod('save', settingsJson(plan.names, updated));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo guardar el horario. Inténtalo de nuevo.',
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        names = plan.names;
        slots = updated;
        if (plan.accepted.isNotEmpty) {
          final starts =
              plan.accepted.map((s) => s['fromDate'] as String).toList()
                ..sort();
          calendarWeek = mondayOf(DateTime.parse(starts.first));
        }
      });
      unawaited(sync());
      touchFeedback(confirm: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Horario importado · ${plan.accepted.length} bloques nuevos',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo reconocer el horario. Selecciona el PDF de IRIS o MiTec y comprueba que tenga texto.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => importingSchedule = false);
    }
  }

  Widget scheduleOption(
    IconData icon,
    String name,
    String subtitle,
    VoidCallback onTap,
  ) => Material(
    color: palette.background,
    borderRadius: BorderRadius.circular(16),
    child: ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: blue),
      ),
      title: Text(
        name,
        style: TextStyle(color: ink, fontWeight: FontWeight.w700),
      ),
      subtitle: note(subtitle),
      trailing: Icon(Icons.chevron_right_rounded, color: muted),
      onTap: onTap,
    ),
  );

  Future<void> moveClass(Slot old, int day, int start) async {
    if (!editingSchedule || movingClass || !slots.contains(old)) return;
    if (old['day'] == day && old['start'] == start) return;
    final moved = movedSlot(old, day, start, slots);
    if (moved == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se puede mover: hora fuera del día o clase superpuesta.',
          ),
        ),
      );
      return;
    }
    movingClass = true;
    final updated = slots.map((s) => identical(s, old) ? moved : s).toList()
      ..sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
    try {
      await channel.invokeMethod('save', settingsJson(names, updated));
      if (!mounted) return;
      setState(() => slots = updated);
      unawaited(sync());
      touchFeedback(confirm: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo guardar el cambio. La clase sigue en su posición anterior.',
            ),
          ),
        );
      }
    } finally {
      movingClass = false;
    }
  }

  List<Slot> get visibleWeekSlots => slotsForWeek(slots, calendarWeek);

  String get weekCaption {
    final end = DateTime(
      calendarWeek.year,
      calendarWeek.month,
      calendarWeek.day + 6,
    );
    final firstMonth = months[calendarWeek.month - 1].substring(0, 3);
    final lastMonth = months[end.month - 1].substring(0, 3);
    if (calendarWeek.year != end.year) {
      return '${calendarWeek.day} $firstMonth ${calendarWeek.year} – ${end.day} $lastMonth ${end.year}';
    }
    if (calendarWeek.month != end.month) {
      return '${calendarWeek.day} $firstMonth – ${end.day} $lastMonth ${end.year}';
    }
    return '${calendarWeek.day}–${end.day} $firstMonth ${end.year}';
  }

  Future<void> chooseWeek() async {
    final date = await showDatePicker(
      context: context,
      initialDate: calendarWeek,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: 'Elegir semana',
      cancelText: 'Cancelar',
      confirmText: 'Ver semana',
    );
    if (date != null && mounted) setState(() => calendarWeek = mondayOf(date));
  }

  Future<void> deleteScheduleClasses() async {
    if (slots.isEmpty || movingClass || importingSchedule) return;
    final counts = <String, int>{};
    for (final slot in slots) {
      final name = slot['name'] as String;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final selected = await sheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title('Borrar clases', 26),
          const SizedBox(height: 8),
          note(
            'Elige qué horarios quitar de todos los periodos. Las materias y fotos originales se conservan.',
          ),
          const SizedBox(height: 16),
          for (final entry in counts.entries) ...[
            scheduleOption(
              Icons.event_busy_outlined,
              entry.key,
              '${entry.value} ${entry.value == 1 ? 'horario' : 'horarios'}',
              () => Navigator.pop(context, entry.key),
            ),
            const SizedBox(height: 8),
          ],
          scheduleOption(
            Icons.delete_sweep_outlined,
            'Todas las clases',
            '${slots.length} horarios de todas las materias',
            () => Navigator.pop(context, '!'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final all = selected == '!';
    final updated = all
        ? <Slot>[]
        : slots.where((slot) => slot['name'] != selected).toList();
    final count = slots.length - updated.length;
    if (count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          all ? '¿Borrar todas las clases?' : '¿Borrar horarios de $selected?',
        ),
        content: Text(
          'Se quitarán $count ${count == 1 ? 'horario' : 'horarios'} de todos los periodos. Las materias y fotos originales no se borran. Los apuntes automáticos se ajustarán al horario restante.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await channel.invokeMethod('save', settingsJson(names, updated));
      if (!mounted) return;
      setState(() => slots = updated);
      unawaited(sync());
      touchFeedback(confirm: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count ${count == 1 ? 'horario eliminado' : 'horarios eliminados'}',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudieron borrar los horarios. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    }
  }

  Widget calendarPage() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: title('Tu horario', 30)),
            TextButton(
              onPressed: initialized
                  ? () => setState(() => editingSchedule = !editingSchedule)
                  : null,
              child: Text(
                editingSchedule ? 'Listo' : 'Editar',
                style: TextStyle(color: blue, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        Row(
          children: [
            action(
              Icons.chevron_left,
              'Semana anterior',
              () => setState(
                () => calendarWeek = DateTime(
                  calendarWeek.year,
                  calendarWeek.month,
                  calendarWeek.day - 7,
                ),
              ),
            ),
            Expanded(
              child: TextButton(
                key: const ValueKey('choose-week'),
                onPressed: chooseWeek,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                ),
                child: Text(
                  weekCaption,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            action(
              Icons.chevron_right,
              'Semana siguiente',
              () => setState(
                () => calendarWeek = DateTime(
                  calendarWeek.year,
                  calendarWeek.month,
                  calendarWeek.day + 7,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  setState(() => calendarWeek = mondayOf(DateTime.now())),
              child: const Text('Hoy'),
            ),
          ],
        ),
        note(weeklyScheduleSummary(visibleWeekSlots)),
        const SizedBox(height: 9),
        if (editingSchedule) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.tint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(child: note('Arrastra o toca para editar.')),
                TextButton.icon(
                  onPressed: slots.isEmpty || movingClass || importingSchedule
                      ? null
                      : deleteScheduleClasses,
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  label: const Text('Borrar clases'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
        Expanded(
          child: WeekCalendar(
            key: ValueKey(dateKey(calendarWeek)),
            weekStart: calendarWeek,
            slots: visibleWeekSlots,
            names: names,
            styles: styles,
            editing: editingSchedule,
            onOpen: (slot) => schedule(slot),
            onAdd: (day, minute) {
              if (initialized && !movingClass) schedule(null, day, minute);
            },
            onMove: moveClass,
          ),
        ),
      ],
    ),
  );

  Future<String?> chooseClassSubject(String? current) async {
    final value = await sheet<String>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: title('Elegir materia', 26)),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final n in names) ...[
            Material(
              color: n == current ? palette.tint : palette.background,
              borderRadius: BorderRadius.circular(13),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                leading: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: subjectColors(n)[0],
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.auto_stories_outlined,
                    color: subjectColors(n)[1],
                    size: 18,
                  ),
                ),
                title: Text(
                  n,
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                trailing: n == current
                    ? Icon(Icons.check_rounded, color: blue)
                    : Icon(Icons.chevron_right_rounded, color: muted),
                onTap: () => Navigator.pop(context, n),
              ),
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 6),
          tap(
            'Nueva materia',
            () => Navigator.pop(context, '!'),
            icon: Icons.add_rounded,
            primary: true,
          ),
        ],
      ),
    );
    if (!mounted || value == null) return null;
    return value == '!' ? await createName() : value;
  }

  Future<void> schedule([Slot? old, int? day, int? minute]) async {
    if (movingClass || !mounted) return;
    String? name = old?['name'] ?? (names.isEmpty ? null : names.first);
    int weekday = old?['day'] ?? day ?? DateTime.now().weekday;
    String from = hour(old?['start'] ?? minute ?? 480);
    String to = hour(
      old?['end'] ?? ((minute ?? 480) + 60).clamp(0, 1440).toInt(),
    );
    String? fromDate = old?['fromDate'] as String?;
    String? toDate = old?['toDate'] as String?;
    Slot candidate(int start, int end) => {
      ...({...?old}
        ..remove('fromDate')
        ..remove('toDate')),
      'day': weekday,
      'name': name,
      'start': start,
      'end': end,
      'fromDate': ?fromDate,
      'toDate': ?toDate,
    };
    bool getBadDates() =>
        fromDate != null && toDate != null && fromDate!.compareTo(toDate!) > 0;
    final result = await sheet<int>(
      (update) => Builder(
        builder: (formContext) {
          final start = parseClassTime(from);
          final end = parseClassTime(to, allowEndOfDay: true);
          final clash =
              start != null &&
              end != null &&
              slots.any(
                (s) =>
                    !identical(s, old) &&
                    slotsOverlap(s, candidate(start, end)),
              );
          final outsidePeriod = !slotOccursInRange(
            candidate(start ?? 0, end ?? 1),
          );
          final error = start == null || end == null
              ? 'Escribe una hora válida, por ejemplo 08:30.'
              : end <= start
              ? 'La clase debe terminar después de empezar.'
              : getBadDates()
              ? 'La fecha de fin debe ser igual o posterior al inicio.'
              : outsidePeriod
              ? 'Ese día no está dentro de las fechas de esta clase.'
              : clash
              ? 'Ya hay otra clase a esa hora.'
              : null;
          final valid = name != null && error == null;
          Widget scheduleRow(
            IconData icon,
            String label,
            String value,
            VoidCallback action, {
            Key? key,
          }) => ListTile(
            key: key,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: Icon(icon, color: blue, size: 21),
            title: Text(label, style: TextStyle(color: muted, fontSize: 13)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: muted, size: 19),
              ],
            ),
            onTap: action,
          );
          Future<void> pickTime(bool isStart) async {
            final selected = await sheet<int>(
              (_) => ScheduleTimePicker(
                label: isStart ? 'Hora de inicio' : 'Hora de fin',
                initial: (isStart ? start : end) ?? (isStart ? 480 : 540),
                allowEndOfDay: !isStart,
              ),
            );
            if (selected != null && formContext.mounted) {
              update(() {
                if (isStart) {
                  from = hour(selected);
                } else {
                  to = hour(selected);
                }
              });
            }
          }

          Future<void> pickValidity(bool isStart) async {
            final initial = (isStart ? fromDate : toDate);
            final suggested = initial == null
                ? DateTime(
                    calendarWeek.year,
                    calendarWeek.month,
                    calendarWeek.day + weekday - 1,
                  )
                : DateTime.parse(initial);
            final selected = await showDatePicker(
              context: formContext,
              initialDate: suggested,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200, 12, 31),
              helpText: isStart ? 'Fecha de inicio' : 'Fecha de fin',
              cancelText: 'Cancelar',
              confirmText: 'Elegir fecha',
            );
            if (selected != null && formContext.mounted) {
              update(() {
                if (isStart) {
                  fromDate = dateKey(selected);
                } else {
                  toDate = dateKey(selected);
                }
              });
            }
          }

          String formatValidity(String? date) {
            if (date == null) return 'Sin límite';
            final value = DateTime.parse(date);
            return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
          }

          final validityLabel = fromDate == null && toDate == null
              ? 'Siempre'
              : '${formatValidity(fromDate)} – ${formatValidity(toDate)}';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: title(
                      old == null ? 'Nueva clase' : 'Editar clase',
                      27,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Materia',
                style: TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: line),
                  ),
                  dense: true,
                  leading: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: name == null
                          ? palette.tint
                          : subjectColors(name!)[0],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.auto_stories_outlined,
                      size: 20,
                      color: name == null ? blue : subjectColors(name!)[1],
                    ),
                  ),
                  title: Text(
                    name ?? 'Elegir o crear materia',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                  trailing: Icon(Icons.expand_more_rounded, color: muted),
                  onTap: () async {
                    FocusScope.of(formContext).unfocus();
                    final selected = await chooseClassSubject(name);
                    if (selected != null && formContext.mounted) {
                      update(() => name = selected);
                    }
                  },
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Se repite cada semana',
                style: TextStyle(
                  color: muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 7),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    scheduleRow(
                      Icons.calendar_month_outlined,
                      'Día',
                      days[weekday - 1],
                      () async {
                        final selected = await sheet<int>(
                          (_) => ScheduleDayPicker(
                            initial: weekday,
                            slots: visibleWeekSlots
                                .where((s) => !identical(s, old))
                                .toList(),
                            names: names,
                            styles: styles,
                          ),
                        );
                        if (selected != null && formContext.mounted) {
                          update(() => weekday = selected);
                        }
                      },
                      key: const ValueKey('class-day'),
                    ),
                    Divider(height: 1, indent: 48, color: line),
                    scheduleRow(
                      Icons.schedule_rounded,
                      'Desde',
                      from,
                      () => pickTime(true),
                      key: const ValueKey('class-start'),
                    ),
                    Divider(height: 1, indent: 48, color: line),
                    scheduleRow(
                      Icons.schedule_rounded,
                      'Hasta',
                      to,
                      () => pickTime(false),
                      key: const ValueKey('class-end'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: palette.background,
                borderRadius: BorderRadius.circular(16),
                child: ExpansionTile(
                  key: const ValueKey('class-validity'),
                  leading: Icon(Icons.date_range_outlined, color: blue),
                  title: Text(
                    'Vigencia',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                  subtitle: note(validityLabel),
                  children: [
                    scheduleRow(
                      Icons.calendar_today_outlined,
                      'Fecha de inicio',
                      formatValidity(fromDate),
                      () => pickValidity(true),
                      key: const ValueKey('class-from-date'),
                    ),
                    Divider(height: 1, indent: 48, color: line),
                    scheduleRow(
                      Icons.event_available_outlined,
                      'Fecha de fin',
                      formatValidity(toDate),
                      () => pickValidity(false),
                      key: const ValueKey('class-to-date'),
                    ),
                    if (fromDate != null || toDate != null)
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          if (fromDate != null)
                            TextButton(
                              onPressed: () => update(() => fromDate = null),
                              child: const Text('Quitar inicio'),
                            ),
                          if (toDate != null)
                            TextButton(
                              onPressed: () => update(() => toDate = null),
                              child: const Text('Quitar fin'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (start != null && end != null && end > start) ...[
                const SizedBox(height: 10),
                Text(
                  '${end - start} min de clase',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 9),
                Text(
                  error,
                  style: TextStyle(
                    color: palette.dark
                        ? const Color(0xffffb4a9)
                        : const Color(0xff9d352b),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              tap(
                'Guardar clase',
                valid ? () => Navigator.pop(context, 1) : null,
                primary: true,
              ),
              if (old != null) ...[
                const SizedBox(height: 8),
                tap('Quitar del horario', () => Navigator.pop(context, 0)),
              ],
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final updated = slots.where((s) => !identical(s, old)).toList();
    if (result == 1) {
      final start = parseClassTime(from);
      final end = parseClassTime(to, allowEndOfDay: true);
      if (name == null ||
          !names.contains(name) ||
          start == null ||
          end == null ||
          end <= start ||
          getBadDates()) {
        return;
      }
      final slot = candidate(start, end);
      if (!slotOccursInRange(slot) ||
          updated.any((s) => slotsOverlap(s, slot))) {
        return;
      }
      updated.add(slot);
    }
    updated.sort((a, b) => (a['start'] as int).compareTo(b['start'] as int));
    try {
      await channel.invokeMethod('save', settingsJson(names, updated));
      if (mounted) {
        setState(() => slots = updated);
        unawaited(sync());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el horario. Inténtalo de nuevo.'),
          ),
        );
      }
    }
  }

  Future<String?> chooseSubject(BuildContext context, String current) =>
      showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: palette.surface,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .72,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Row(
                  children: [
                    Expanded(child: title('Elegir materia', 26)),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.pop(ctx),
                      icon: Icon(Icons.close_rounded, color: muted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                note('Al elegir una materia, se guardará el apunte ahí.'),
                const SizedBox(height: 12),
                for (final n in [...names, ''])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Material(
                      borderRadius: BorderRadius.circular(16),
                      color: n == current ? palette.tint : paper,
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: subjectColors(n)[0],
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            n.isEmpty
                                ? Icons.folder_open_rounded
                                : Icons.auto_stories_rounded,
                            size: 20,
                            color: subjectColors(n)[1],
                          ),
                        ),
                        title: Text(
                          label(n),
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: n == current
                            ? Icon(Icons.check_circle_rounded, color: blue)
                            : Icon(Icons.chevron_right_rounded, color: muted),
                        onTap: () {
                          touchFeedback();
                          Navigator.pop(ctx, n);
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<void> picture(Map p) async {
    final reviewing = p['state'] == 1;
    final sourceSubject = view;
    final candidates = items.where((item) {
      if (reviewing) return item['state'] == 1;
      return item['state'] == 2 &&
          (sourceSubject == null || subject(item) == sourceSubject);
    }).toList();
    if (!candidates.any((item) => item['id'] == p['id'])) candidates.add(p);
    Map shown = p;
    bool saving = false;
    final tag = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (context, update) {
            final suggested = subject(shown);
            final colors = subjectColors(suggested);
            final current = candidates.indexWhere(
              (item) => item['id'] == shown['id'],
            );
            void select(int index) {
              if (saving ||
                  index < 0 ||
                  index >= candidates.length ||
                  index == current) {
                return;
              }
              touchFeedback();
              update(() => shown = candidates[index]);
            }

            Widget sideArrow(bool previous) => IconButton(
              tooltip: previous ? 'Foto anterior' : 'Foto siguiente',
              onPressed:
                  !saving &&
                      (previous ? current > 0 : current < candidates.length - 1)
                  ? () => select(current + (previous ? -1 : 1))
                  : null,
              icon: Icon(
                previous
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
              ),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xcc171b2b),
                disabledBackgroundColor: const Color(0x66171b2b),
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white38,
                side: const BorderSide(color: Colors.white30),
                minimumSize: const Size(48, 48),
              ),
            );

            Future<void> applyInViewer(String value) async {
              if (saving) return;
              final previous = shown;
              final position = candidates.indexWhere(
                (item) => item['id'] == previous['id'],
              );
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              update(() => saving = true);
              final saved = await persistPhotoTag(
                previous,
                value,
                onUndo: () {
                  if (!ctx.mounted || !context.mounted) return;
                  update(() {
                    final index = candidates.indexWhere(
                      (item) => item['id'] == previous['id'],
                    );
                    if (index >= 0) {
                      candidates[index] = previous;
                    } else {
                      candidates.insert(
                        position.clamp(0, candidates.length),
                        previous,
                      );
                    }
                    if (shown['id'] == previous['id']) shown = previous;
                  });
                },
              );
              if (!ctx.mounted || !context.mounted) return;
              if (!saved) {
                update(() => saving = false);
                return;
              }
              final editedIndex = candidates.indexWhere(
                (item) => item['id'] == previous['id'],
              );
              if (editedIndex < 0) {
                update(() => saving = false);
                return;
              }
              final exitsGallery =
                  value == '!' ||
                  (sourceSubject != null && sourceSubject != value);
              if (exitsGallery && candidates.length == 1) {
                Navigator.pop(ctx);
                return;
              }
              update(() {
                saving = false;
                if (exitsGallery) {
                  candidates.removeAt(editedIndex);
                  shown =
                      candidates[editedIndex.clamp(0, candidates.length - 1)];
                } else {
                  final changed = {...previous, 'fixed': true, 'tag': value};
                  candidates[editedIndex] = changed;
                  shown = changed;
                }
              });
            }

            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
                systemNavigationBarColor: Color(0xff171b2b),
                systemNavigationBarIconBrightness: Brightness.light,
              ),
              child: Scaffold(
                backgroundColor: const Color(0xff171b2b),
                body: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, limits) => Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 14, 4),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Volver',
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      reviewing
                                          ? 'Confirmar foto'
                                          : 'Apunte original',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      shown['time'] == 0
                                          ? 'Sin fecha'
                                          : day(date(shown)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xffd6dcf0),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (reviewing || candidates.length > 1)
                                Text(
                                  '${current + 1} de ${candidates.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                SwipePhoto(
                                  key: ValueKey(shown['id']),
                                  onPrevious: current > 0 && !saving
                                      ? () => select(current - 1)
                                      : null,
                                  onNext:
                                      current < candidates.length - 1 && !saving
                                      ? () => select(current + 1)
                                      : null,
                                  child: Center(
                                    child: photo(shown, large: true),
                                  ),
                                ),
                                if (candidates.length > 1) ...[
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: sideArrow(true),
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: sideArrow(false),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (reviewing &&
                            candidates.length > 1 &&
                            limits.maxHeight > 570)
                          SizedBox(
                            height: 58,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              itemCount: candidates.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 7),
                              itemBuilder: (_, index) {
                                final item = candidates[index];
                                final selected = shown['id'] == item['id'];
                                return Semantics(
                                  button: true,
                                  selected: selected,
                                  label: 'Foto ${index + 1}',
                                  child: InkWell(
                                    onTap: () => select(index),
                                    child: Container(
                                      width: 50,
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(0xffb5a5ff)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(7),
                                        child: photo(item),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                          ),
                          constraints: BoxConstraints(
                            maxHeight: limits.maxHeight * .60,
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (reviewing) ...[
                                  title('¿Es un apunte?', 24),
                                  const SizedBox(height: 6),
                                  note('Guárdalo o déjalo fuera de Quaterno.'),
                                  const SizedBox(height: 13),
                                ],
                                Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: colors[0],
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        suggested.isEmpty
                                            ? Icons.folder_open_rounded
                                            : Icons.auto_stories_rounded,
                                        color: colors[1],
                                        size: 23,
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            reviewing
                                                ? 'Materia sugerida'
                                                : 'Materia',
                                            style: TextStyle(
                                              color: muted,
                                              fontSize: 12,
                                            ),
                                          ),
                                          Text(
                                            label(suggested),
                                            style: TextStyle(
                                              color: ink,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 17,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (reviewing)
                                      TextButton(
                                        onPressed: () async {
                                          final value = await chooseSubject(
                                            ctx,
                                            suggested,
                                          );
                                          if (ctx.mounted && value != null) {
                                            Navigator.pop(ctx, value);
                                          }
                                        },
                                        child: const Text('Otra materia'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                tap(
                                  reviewing
                                      ? 'Guardar apunte'
                                      : 'Cambiar materia',
                                  saving
                                      ? null
                                      : () async {
                                          if (reviewing) {
                                            Navigator.pop(ctx, suggested);
                                          } else {
                                            final value = await chooseSubject(
                                              ctx,
                                              suggested,
                                            );
                                            if (ctx.mounted &&
                                                context.mounted &&
                                                value != null) {
                                              await applyInViewer(value);
                                            }
                                          }
                                        },
                                  primary: true,
                                  icon: reviewing
                                      ? Icons.check_rounded
                                      : Icons.edit_outlined,
                                ),
                                TextButton.icon(
                                  onPressed: saving
                                      ? null
                                      : () async {
                                          touchFeedback();
                                          if (reviewing) {
                                            Navigator.pop(ctx, '!');
                                          } else {
                                            await applyInViewer('!');
                                          }
                                        },
                                  icon: const Icon(
                                    Icons.visibility_off_outlined,
                                    size: 19,
                                  ),
                                  label: Text(
                                    reviewing
                                        ? 'No es un apunte'
                                        : 'Ocultar de Quaterno',
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: muted,
                                    minimumSize: const Size(48, 48),
                                  ),
                                ),
                                Text(
                                  'La foto original no se borra.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    if (tag != null && mounted) await persistPhotoTag(shown, tag);
  }

  Future<bool> persistPhotoTag(
    Map p,
    String tag, {
    VoidCallback? onUndo,
  }) async {
    try {
      await channel.invokeMethod('tag', {'id': p['id'], 'tag': tag});
      await sync();
      if (!mounted) return true;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: mint,
            behavior: onUndo == null
                ? SnackBarBehavior.fixed
                : SnackBarBehavior.floating,
            // Keep confirmation above the editing controls during batch review.
            margin: onUndo == null
                ? null
                : EdgeInsets.fromLTRB(
                    12,
                    0,
                    12,
                    MediaQuery.sizeOf(context).height * .32,
                  ),
            content: Text(
              tag == '!'
                  ? 'Oculta de Quaterno. Original intacto.'
                  : 'Guardado en ${label(tag)}',
              style: const TextStyle(color: Color(0xff20283a)),
            ),
            action: SnackBarAction(
              textColor: const Color(0xff20283a),
              label: 'Deshacer',
              onPressed: () async {
                try {
                  await channel.invokeMethod('tag', {
                    'id': p['id'],
                    'tag': p['fixed'] ? p['tag'] : null,
                  });
                  await sync();
                  onUndo?.call();
                } catch (_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No se pudo deshacer. Inténtalo de nuevo.',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        );
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el cambio. Inténtalo de nuevo.'),
          ),
        );
      }
      return false;
    }
  }

  Widget thumb(Map p, {bool hero = false}) {
    final name = label(subject(p));
    final colors = subjectColors(subject(p));
    return Semantics(
      button: true,
      label: 'Abrir foto de $name',
      child: Card(
        margin: const EdgeInsets.only(bottom: 13),
        elevation: 0,
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(hero ? 23 : 16),
        ),
        child: InkWell(
          onTap: () {
            touchFeedback();
            picture(p);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: hero ? 1.58 : 1.08,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(hero ? 23 : 16),
                  child: photo(p),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 3,
                  vertical: hero ? 10 : 8,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors[1],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          fontSize: hero ? 16 : 13,
                        ),
                      ),
                    ),
                    if (p['time'] != 0 && hero)
                      Text(
                        hour(date(p).hour * 60 + date(p).minute),
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> gallery(List<Map> photos, {bool previewHero = true}) {
    final groups = <String, List<Map>>{};
    for (final p in photos) {
      groups
          .putIfAbsent(
            p['time'] == 0
                ? 'Sin fecha'
                : DateUtils.isSameDay(date(p), DateTime.now())
                ? 'Hoy'
                : day(date(p)),
            () => [],
          )
          .add(p);
    }
    final result = <Widget>[];
    for (final entry in groups.entries) {
      final list = entry.value;
      result.add(
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: Row(
            children: [
              Expanded(child: title(entry.key, 19)),
              Text(
                '${list.length} ${list.length == 1 ? 'foto' : 'fotos'}',
                style: TextStyle(color: muted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
      if (previewHero && (result.length == 1 || list.length.isOdd)) {
        result.add(thumb(list.removeAt(0), hero: true));
      }
      for (int i = 0; i < list.length; i += 2) {
        result.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: thumb(list[i])),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < list.length
                    ? thumb(list[i + 1])
                    : const SizedBox(),
              ),
            ],
          ),
        );
      }
    }
    return result;
  }

  Widget surface({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: palette.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: line),
    ),
    child: child,
  );

  Widget reviewCard(List<Map> photos) {
    final count = photos.length;
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      color: const Color(0xff332f76),
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff332f76), Color(0xff6752b2)],
          ),
        ),
        child: InkWell(
          onTap: () {
            touchFeedback();
            open('!');
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, limits) {
                final showStack =
                    limits.maxWidth >= 275 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 18;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Por revisar',
                            style: TextStyle(
                              color: Color(0xffddd6ff),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '$count',
                            style: const TextStyle(
                              fontFamily: 'SpaceGrotesk',
                              fontSize: 40,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            count == 1 ? 'foto pendiente' : 'fotos pendientes',
                            style: const TextStyle(
                              color: Color(0xfff1edff),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xfff3efff),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Revisar ahora',
                                    style: TextStyle(
                                      color: Color(0xff423a93),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: Color(0xff423a93),
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (showStack)
                      SizedBox(
                        width: 132,
                        height: 130,
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            for (int i = 0; i < photos.length && i < 3; i++)
                              Positioned(
                                left: [38.0, 3.0, 37.0][i],
                                top: [4.0, 35.0, 66.0][i],
                                child: Transform.rotate(
                                  angle: [-.13, .12, -.07][i],
                                  child: Container(
                                    width: 88,
                                    height: 61,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xfff8f5ef),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: .18,
                                          ),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: photo(photos[i]),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget subjectSchedule(String name) {
    final classes = slots.where((s) => s['name'] == name).toList()
      ..sort((a, b) {
        final day = (a['day'] as int).compareTo(b['day']);
        return day == 0
            ? (a['start'] as int).compareTo(b['start'] as int)
            : day;
      });
    if (classes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 9, top: 8),
      child: surface(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(Icons.calendar_month_rounded, color: blue),
          title: Text(
            'Clases semanales',
            style: TextStyle(
              color: ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          subtitle: Text(
            '${classes.length} ${classes.length == 1 ? 'clase' : 'clases'}',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          children: [
            LayoutBuilder(
              builder: (context, limits) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final slot in classes)
                    SizedBox(
                      width: limits.maxWidth >= 250
                          ? (limits.maxWidth - 8) / 2
                          : limits.maxWidth,
                      child: Material(
                        color: paper,
                        borderRadius: BorderRadius.circular(12),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          title: Text(
                            days[slot['day'] - 1],
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${hour(slot['start'])} – ${hour(slot['end'])}',
                          ),
                          onTap: () => schedule(slot),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget emptyAlbum() => surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Center(child: SizedBox(width: 144, child: NotebookCover('Quaterno'))),
        const SizedBox(height: 22),
        title('Tus fotos de clase, juntas.', 26),
        const SizedBox(height: 10),
        note(
          'Quaterno busca apuntes de tu horario de clase, con 15 minutos de margen. No sube tus fotos a internet.',
        ),
        const SizedBox(height: 24),
        tap(
          'Elegir acceso a fotos',
          busy ? null : () => sync('allow'),
          icon: Icons.photo_library_outlined,
          primary: true,
        ),
        const SizedBox(height: 12),
        tap(
          'Importar una foto',
          busy ? null : () => sync('pick'),
          icon: Icons.add_photo_alternate_outlined,
        ),
      ],
    ),
  );

  Widget notebook(String name, List<Map> photos) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Abrir ${label(name)}',
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              touchFeedback();
              open(name);
            },
            child: NotebookCover(
              name,
              colorIndex: names.indexOf(name),
              style: styles[name],
              photo: photos.isEmpty ? null : photo(photos.first),
            ),
          ),
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => open(name),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label(name),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${photos.length} ${photos.length == 1 ? 'foto' : 'fotos'}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        name.isEmpty
                            ? 'Por organizar'
                            : slots
                                  .where((s) => s['name'] == name)
                                  .map(
                                    (s) => const [
                                      'Lun',
                                      'Mar',
                                      'Mié',
                                      'Jue',
                                      'Vie',
                                      'Sáb',
                                      'Dom',
                                    ][s['day'] - 1],
                                  )
                                  .toSet()
                                  .join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (name.isNotEmpty)
              IconButton(
                tooltip: 'Editar ${label(name)}',
                onPressed: () => createName(name),
                icon: Icon(Icons.edit_outlined, color: muted, size: 18),
              ),
          ],
        ),
      ],
    ),
  );

  Widget subjectHeader(String name, int count) {
    final classes = slotsForWeek(
      slots,
      DateTime.now(),
    ).where((s) => s['name'] == name).length;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: palette.tint,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: NotebookCover(
              name,
              colorIndex: names.indexOf(name),
              style: styles[name],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title(label(name), 23),
                const SizedBox(height: 9),
                Text(
                  '$classes ${classes == 1 ? 'clase semanal' : 'clases semanales'}',
                  style: TextStyle(
                    color: blue,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$count ${count == 1 ? 'foto' : 'fotos'}',
                  style: TextStyle(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void open(String? name) => setState(() => view = name);

  @override
  Widget build(BuildContext context) {
    // A short, one-time entrance can finish even when the first scan is fast.
    // On a load error, show the error immediately instead.
    if (starting || (!brandFinished && warning == null)) {
      return QuaternoStartup(
        ready: widget.entranceReady,
        onComplete: () {
          if (mounted && !brandFinished) setState(() => brandFinished = true);
        },
      );
    }
    final album = items.where((p) => p['state'] == 2).toList();
    final review = items.where((p) => p['state'] == 1).toList();
    final home = tab == 0 && view == null;
    final heading = view == null
        ? ['Tus apuntes', 'Materias', 'Tu horario'][tab]
        : view == '!'
        ? 'Por revisar'
        : label(view!);
    final subjects = [...names, if (album.any((p) => subject(p) == '')) ''];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: palette.dark
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: palette.dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: palette.background,
        systemNavigationBarIconBrightness: palette.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: PopScope(
        canPop: view == null,
        onPopInvokedWithResult: (ok, _) {
          if (!ok) open(null);
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 3),
                  child: Row(
                    children: [
                      if (view != null)
                        action(
                          Icons.arrow_back_rounded,
                          'Volver',
                          () => open(null),
                        )
                      else ...[
                        SizedBox(
                          width: 35,
                          height: 35,
                          child: CustomPaint(
                            painter: QuaternoMarkPainter(
                              primary: palette.dark
                                  ? const Color(0xffa79af8)
                                  : const Color(0xff4b55c8),
                              secondary: palette.dark
                                  ? const Color(0xff7864db)
                                  : const Color(0xff785ad2),
                              tail: palette.dark
                                  ? QuaternoStartup.mint
                                  : const Color(0xff27a079),
                            ),
                          ),
                        ),
                        const SizedBox(width: 0),
                        Expanded(
                          child: Text(
                            'uaterno',
                            semanticsLabel: 'Quaterno',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontFamily: 'SpaceGrotesk',
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.8,
                            ),
                          ),
                        ),
                      ],
                      if (view != null) const Spacer(),
                      if (widget.onToggleTheme != null && view == null) ...[
                        action(
                          palette.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          palette.dark ? 'Modo Papel' : 'Modo Tinta',
                          () => widget.onToggleTheme!(palette.dark),
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (tab == 1 && view == null)
                        action(
                          Icons.add_rounded,
                          'Nueva materia',
                          initialized ? createName : null,
                        ),
                      if (home) ...[
                        action(
                          Icons.add_photo_alternate_outlined,
                          'Importar foto',
                          busy ? null : () => sync('pick'),
                        ),
                        const SizedBox(width: 2),
                        action(
                          Icons.sync_rounded,
                          'Sincronizar',
                          busy ? null : sync,
                        ),
                      ],
                      if (view == null && tab == 2)
                        TextButton.icon(
                          onPressed: initialized && !importingSchedule
                              ? addSchedule
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 21),
                          label: const Text('Agregar'),
                        ),
                      if (view != null && view != '!' && view!.isNotEmpty)
                        action(
                          Icons.edit_outlined,
                          'Editar materia',
                          () => createName(view),
                        ),
                    ],
                  ),
                ),
                if (busy)
                  LinearProgressIndicator(
                    minHeight: 2,
                    color: blue,
                    backgroundColor: line,
                  ),
                Expanded(
                  child: view == null && tab == 2
                      ? calendarPage()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
                          key: ValueKey('$tab:$view'),
                          children: [
                            if (view != null && view != '!' && view!.isNotEmpty)
                              subjectHeader(
                                view!,
                                album.where((p) => subject(p) == view).length,
                              )
                            else
                              title(heading, 30),
                            const SizedBox(height: 8),
                            if (warning != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: note(warning!),
                              ),
                            if (busy)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: note(
                                  remaining > 0
                                      ? 'Quedan $remaining fotos por analizar.'
                                      : 'Buscando apuntes…',
                                ),
                              ),
                            if (view != null) ...[
                              if (view != '!' && view!.isNotEmpty)
                                subjectSchedule(view!),
                              if (view == '!') ...[
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: palette.tint,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        '${review.length}',
                                        style: TextStyle(
                                          color: blue,
                                          fontFamily: 'SpaceGrotesk',
                                          fontSize: 28,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            title('Fotos pendientes', 17),
                                            note(
                                              'Los originales siempre se conservan.',
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (view != '!') ...[
                                const SizedBox(height: 13),
                                title('Apuntes', 22),
                                const SizedBox(height: 10),
                              ],
                              if (!busy &&
                                  (view == '!'
                                      ? review.isEmpty
                                      : !album.any((p) => subject(p) == view)))
                                surface(
                                  child: Column(
                                    children: [
                                      Icon(
                                        view == '!'
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.auto_stories_outlined,
                                        color: blue,
                                        size: 42,
                                      ),
                                      const SizedBox(height: 12),
                                      title(
                                        view == '!'
                                            ? 'Todo revisado.'
                                            : 'Tu cuaderno está listo',
                                        19,
                                      ),
                                      if (view != '!') ...[
                                        const SizedBox(height: 6),
                                        note('Tus fotos aparecerán aquí.'),
                                      ],
                                    ],
                                  ),
                                ),
                              if (view != '!') ...[
                                const SizedBox(height: 12),
                                tap(
                                  'Agregar foto',
                                  busy ? null : () => sync('pick', view),
                                  icon: Icons.add_photo_alternate_outlined,
                                  primary: true,
                                ),
                              ],
                              ...gallery(
                                view == '!'
                                    ? review
                                    : album
                                          .where((p) => subject(p) == view)
                                          .toList(),
                                previewHero: view != '!',
                              ),
                            ] else if (home) ...[
                              note(day(DateTime.now())),
                              const SizedBox(height: 10),
                              if (access == 0 && !busy) ...[
                                const SizedBox(height: 12),
                                emptyAlbum(),
                              ],
                              if (access == 1)
                                tap(
                                  'Acceso limitado · Cambiar',
                                  busy ? null : () => sync('allow'),
                                  icon: Icons.photo_library_outlined,
                                ),
                              if (review.isNotEmpty) reviewCard(review),
                              if (album.isEmpty && access != 0 && !busy) ...[
                                const SizedBox(height: 16),
                                surface(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      title(
                                        'Tu próximo apunte empieza aquí',
                                        22,
                                      ),
                                      const SizedBox(height: 10),
                                      note(
                                        slots.isEmpty
                                            ? 'Agrega tu horario para encontrar fotos de clase automáticamente.'
                                            : 'Solo buscamos fotos de clase, hasta 15 minutos antes o después.',
                                      ),
                                      const SizedBox(height: 18),
                                      tap(
                                        'Sincronizar fotos',
                                        sync,
                                        primary: true,
                                        icon: Icons.sync_rounded,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              ...gallery(album),
                            ] else if (tab == 1) ...[
                              note(
                                '${names.length} ${names.length == 1 ? 'materia' : 'materias'} en tu biblioteca',
                              ),
                              const SizedBox(height: 16),

                              if (subjects.isEmpty && initialized)
                                surface(
                                  child: note(
                                    'Crea tu primera materia para reunir sus fotos.',
                                  ),
                                ),
                              for (int i = 0; i < subjects.length; i += 2)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 13),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: notebook(
                                          subjects[i],
                                          album
                                              .where(
                                                (p) =>
                                                    subject(p) == subjects[i],
                                              )
                                              .toList(),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: i + 1 < subjects.length
                                            ? notebook(
                                                subjects[i + 1],
                                                album
                                                    .where(
                                                      (p) =>
                                                          subject(p) ==
                                                          subjects[i + 1],
                                                    )
                                                    .toList(),
                                              )
                                            : const SizedBox(),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: MargenDock(
            selected: tab,
            onSelect: (i) => setState(() {
              view = null;
              tab = i;
              editingSchedule = false;
            }),
          ),
        ),
      ),
    );
  }
}
