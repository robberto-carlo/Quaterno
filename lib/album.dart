import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'agenda.dart';
// The album reads these colors from the current theme, not the fixed ones.
import 'design.dart' hide blue, ink, line, muted, paper;
import 'week_calendar.dart';
import 'startup.dart';
import 'tec_schedule.dart';
import 'schedule_pickers.dart';
import 'cover_picker.dart';
import 'photos.dart';
import 'top_notice.dart';

part 'album/folders.dart';
part 'album/subjects.dart';
part 'album/class_form.dart';
part 'album/schedule_import.dart';
part 'album/schedule_page.dart';
part 'album/photos.dart';
part 'album/review.dart';

/// Bridge to the Android side: gallery, settings and PDF reading.
const channel = MethodChannel('margen');

/// The whole app after the entrance: notes, subjects and timetable.
class Album extends StatefulWidget {
  final ValueChanged<bool>? onToggleTheme;
  final Future<void>? entranceReady;
  const Album({super.key, this.onToggleTheme, this.entranceReady});
  @override
  State<Album> createState() => _AlbumState();
}

/// State and helpers shared by every part of the album.
abstract class _AlbumBase extends State<Album> with WidgetsBindingObserver {
  MargenPalette get palette => MargenPalette.of(context);
  Color get ink => palette.text;
  Color get muted => palette.secondary;
  Color get blue => palette.accent;
  Color get paper => palette.background;
  Color get line => palette.border;
  List<String> names = [];
  List<Slot> slots = [];
  Map<String, CoverStyle> styles = {};
  // Subject -> folder. The rest are shown directly in "Materias".
  Map<String, String> folders = {};
  String? openFolder;
  List<String> get looseNames =>
      names.where((n) => !folders.containsKey(n)).toList();
  bool hasClasses(String name) => slots.any(
    (s) =>
        s['name'] == name &&
        (s['toDate'] as String? ?? '9').compareTo(dateKey(DateTime.now())) >= 0,
  );

  /// Subjects offered for photos and classes: all but the finished ones.
  List<String> get activeNames =>
      names.where((n) => folders[n] == null || hasClasses(n)).toList();
  List<Map> items = [];
  final thumbnails = ThumbnailCache(channel);
  int tab = 0, access = 0, remaining = 0;
  bool editingSchedule = false, movingClass = false;
  List<Slot> slotsBeforeEditing = [];
  bool importingSchedule = false;
  DateTime calendarWeek = mondayOf(DateTime.now());
  DateTime lastCurrentWeek = mondayOf(DateTime.now());
  bool initialized = false;
  bool starting = true;
  bool brandFinished = false;
  bool busy = false, active = true, again = false;
  String? view, warning;
  // Ids of the photos chosen in "Por revisar".
  final picked = <Object?>{};
  bool savingPicked = false;
  bool get selecting => view == '!' && picked.isNotEmpty;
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

  /// Loads the settings once and scans the gallery, a few photos at a time.
  /// [action] runs first, such as picking a photo for the subject [target].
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
        final rawFolders = settings['folders'];
        if (rawFolders is Map) {
          folders = {
            // Saved order: the newest folder is the last one.
            for (final MapEntry(:key, :value) in rawFolders.entries)
              if (names.contains(key) && value is String) key: value,
          };
        }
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
        picked.retainAll({
          for (final p in items)
            if (p['state'] == 1) p['id'],
        });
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

  /// Decodes a photo ahead of time, so it is ready when shown.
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

  /// The subject chosen by hand, or the one whose class was being taught.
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
    bool danger = false,
  }) => PressButton(text, onTap, icon: icon, primary: primary, danger: danger);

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

  /// [footer] stays in sight below the scrolling content.
  Future<T?> sheet<T>(
    Widget Function(StateSetter) render, {
    Widget Function()? footer,
  }) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: palette.surface,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (_, update) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  4,
                  24,
                  footer == null ? 32 : 4,
                ),
                child: render(update),
              ),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
                child: footer(),
              ),
          ],
        ),
      ),
    ),
  );

  /// Everything that is stored, with the given changes applied.
  String settingsJson(
    List<String> updatedNames,
    List<Slot> updatedSlots, [
    Map<String, CoverStyle>? updatedStyles,
    Map<String, String>? updatedFolders,
  ]) => jsonEncode({
    'names': updatedNames,
    'slots': updatedSlots,
    'covers': (updatedStyles ?? styles).map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'folders': updatedFolders ?? folders,
  });
  List<Color> subjectColors(String name) =>
      courseColors(name, index: names.indexOf(name), style: styles[name]);

  List<Slot> get visibleWeekSlots => slotsForWeek(slots, calendarWeek);

  Set<int> scheduledDays(String name) => {
    for (final s in slots)
      if (s['name'] == name) s['day'] as int,
  };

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

  void open(String? name) => setState(() => view = name);

  /// Implemented by [_ClassForm]; subjects also open it.
  Future<void> schedule([Slot? old, int? day, int? minute]);
}

class _AlbumState extends _AlbumBase
    with
        _Folders,
        _Subjects,
        _ClassForm,
        _ScheduleImport,
        _SchedulePage,
        _Photos,
        _Review {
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

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380),
    switchInCurve: Curves.easeOutCubic,
    child: KeyedSubtree(
      key: ValueKey(starting || (!brandFinished && warning == null)),
      child: page(context),
    ),
  );

  /// The current screen: header, content, main button and dock.
  Widget page(BuildContext context) {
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
    final folder = tab == 1 ? openFolder : null;
    final heading = view == null
        ? folder ?? ['Tus apuntes', 'Materias', 'Tu horario'][tab]
        : view == '!'
        ? 'Por revisar'
        : label(view!);
    final subjects = folder != null
        ? names.where((n) => folders[n] == folder).toList()
        : [...looseNames, if (album.any((p) => subject(p) == '')) ''];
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
        canPop: view == null && folder == null,
        onPopInvokedWithResult: (ok, _) {
          if (ok) return;
          setState(() {
            if (selecting) {
              picked.clear();
            } else if (view != null) {
              view = null;
            } else {
              openFolder = null;
            }
          });
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 3),
                  child: Row(
                    children: [
                      if (selecting) ...[
                        action(
                          Icons.close_rounded,
                          'Cancelar selección',
                          () => setState(picked.clear),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${picked.length} ${picked.length == 1 ? 'elegida' : 'elegidas'}',
                              style: TextStyle(
                                color: ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ] else if (view != null || folder != null)
                        action(
                          Icons.arrow_back_rounded,
                          'Volver',
                          () => view != null
                              ? open(null)
                              : setState(() => openFolder = null),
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
                      if ((view != null || folder != null) && !selecting)
                        const Spacer(),
                      if (folder != null && view == null) folderMenu(folder),
                      if (widget.onToggleTheme != null &&
                          view == null &&
                          folder == null) ...[
                        action(
                          palette.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          palette.dark ? 'Modo Papel' : 'Modo Tinta',
                          () => widget.onToggleTheme!(palette.dark),
                        ),
                        const SizedBox(width: 4),
                      ],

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
                          padding: EdgeInsets.fromLTRB(
                            20,
                            14,
                            20,
                            view == null && tab == 1 ? 90 : 26,
                          ),
                          key: ValueKey('$tab:$folder:$view'),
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
                                if (review.length > 1) pickChips(review),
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
                              if (review.isNotEmpty) ...[
                                reviewCard(review),
                                const SizedBox(height: 10),
                              ],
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
                                folder != null
                                    ? '${subjects.length} ${subjects.length == 1 ? 'materia' : 'materias'}'
                                    : '${names.length} ${names.length == 1 ? 'materia' : 'materias'} en tu biblioteca',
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
                              if (folder == null) ...[
                                if (folders.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  title('Carpetas', 20),
                                  const SizedBox(height: 12),
                                  for (final f in {
                                    ...folders.values,
                                  }.toList().reversed)
                                    folderTile(f),
                                ],
                                if (looseNames.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  tap(
                                    'Crear carpeta',
                                    editFolder,
                                    icon: Icons.create_new_folder_outlined,
                                  ),
                                ],
                              ],
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
          floatingActionButton: view != null || folder != null || tab == 0
              ? null
              : tab == 2 && editingSchedule
              ? MorphButton(
                  icon: Icons.check_rounded,
                  tooltip: 'Listo',
                  label: 'Listo',
                  onTap: () => setState(() => editingSchedule = false),
                )
              : MorphButton(
                  icon: Icons.add_rounded,
                  tooltip: tab == 1 ? 'Nueva materia' : 'Agregar',
                  onTap: !initialized || (tab == 2 && importingSchedule)
                      ? null
                      : tab == 1
                      ? createName
                      : addSchedule,
                ),
          bottomNavigationBar: selecting
              ? pickedBar()
              : MargenDock(
                  selected: tab,
                  onSelect: (i) => setState(() {
                    view = null;
                    openFolder = null;
                    tab = i;
                    editingSchedule = false;
                  }),
                ),
        ),
      ),
    );
  }
}
