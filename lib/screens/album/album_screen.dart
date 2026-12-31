import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quaterno/models/class_slot.dart';
import 'package:quaterno/models/cover_style.dart';
import 'package:quaterno/screens/startup/startup_screen.dart';
import 'package:quaterno/services/platform_channel.dart';
import 'package:quaterno/services/schedule_import_plan.dart';
import 'package:quaterno/services/tec_schedule_parser.dart';
import 'package:quaterno/services/thumbnail_cache.dart';
import 'package:quaterno/theme/app_palette.dart';
import 'package:quaterno/utils/count_label.dart';
import 'package:quaterno/utils/date_time.dart';
import 'package:quaterno/utils/touch_feedback.dart';
import 'package:quaterno/widgets/action_icon_button.dart';
import 'package:quaterno/widgets/app_button.dart';
import 'package:quaterno/widgets/app_texts.dart';
import 'package:quaterno/widgets/bottom_dock.dart';
import 'package:quaterno/widgets/cover_picker.dart';
import 'package:quaterno/widgets/morphing_button.dart';
import 'package:quaterno/widgets/notebook_cover.dart';
import 'package:quaterno/widgets/photo_image.dart';
import 'package:quaterno/widgets/quaterno_mark.dart';
import 'package:quaterno/widgets/schedule_day_picker.dart';
import 'package:quaterno/widgets/schedule_time_picker.dart';
import 'package:quaterno/widgets/sheet_header.dart';
import 'package:quaterno/widgets/surface_card.dart';
import 'package:quaterno/widgets/swipeable_photo.dart';
import 'package:quaterno/widgets/top_notice.dart';
import 'package:quaterno/widgets/week_calendar.dart';
import 'package:quaterno/widgets/weekday_dots.dart';

part 'folders_section.dart';
part 'subjects_section.dart';
part 'class_form.dart';
part 'schedule_import_sheet.dart';
part 'schedule_section.dart';
part 'photos_section.dart';
part 'review_section.dart';

/// Value of [_AlbumScreenBase.currentView] while reviewing photos.
const reviewView = '!';

/// Tag of the photos that are not notes; Android skips them.
const hiddenTag = '!';

// Answers of the choosers that are not the name of a subject.
const newSubjectChoice = '!';
const allClassesChoice = '!';

/// The whole app after the entrance: notes, subjects and timetable.
class AlbumScreen extends StatefulWidget {
  final ValueChanged<bool>? onToggleTheme;
  final Future<void>? entranceReady;
  const AlbumScreen({super.key, this.onToggleTheme, this.entranceReady});
  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

/// State and helpers shared by every part of the album.
abstract class _AlbumScreenBase extends State<AlbumScreen>
    with WidgetsBindingObserver {
  AppPalette get palette => AppPalette.of(context);
  Color get textColor => palette.text;
  Color get secondaryColor => palette.secondary;
  Color get accentColor => palette.accent;
  Color get backgroundColor => palette.background;
  Color get borderColor => palette.border;
  List<String> subjectNames = [];
  List<Slot> slots = [];
  Map<String, CoverStyle> coverStyles = {};
  // Subject -> folder. The rest are shown directly in "Materias".
  Map<String, String> folders = {};
  String? openFolder;
  List<String> get looseSubjects =>
      subjectNames.where((n) => !folders.containsKey(n)).toList();
  bool hasClasses(String name) => slots.any(
    (s) =>
        s['name'] == name &&
        (s['toDate'] as String? ?? '9').compareTo(dateKey(DateTime.now())) >= 0,
  );

  /// Subjects offered for photos and classes: all but the finished ones.
  List<String> get activeSubjects =>
      subjectNames.where((n) => folders[n] == null || hasClasses(n)).toList();
  List<Map> items = [];
  final thumbnails = ThumbnailCache(platformChannel);
  int tabIndex = 0, photoAccess = 0, remainingPhotos = 0;
  bool editingSchedule = false, movingClass = false;
  List<Slot> slotsBeforeEditing = [];
  bool importingSchedule = false;
  DateTime calendarWeek = mondayOf(DateTime.now());
  DateTime lastCurrentWeek = mondayOf(DateTime.now());
  bool initialized = false;
  bool isStarting = true;
  bool brandFinished = false;
  bool isScanning = false, isForeground = true, scanAgain = false;
  String? currentView, warning;
  // Ids of the photos chosen in "Por revisar".
  final pickedPhotoIds = <Object?>{};
  bool savingPicked = false;
  bool get isSelecting =>
      currentView == reviewView && pickedPhotoIds.isNotEmpty;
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
      isForeground = true;
      if (isScanning) {
        scanAgain = true;
      } else {
        sync();
      }
    }
    if (s == AppLifecycleState.paused) {
      isForeground = false;
      setState(() => items = []);
    }
  }

  /// Loads the settings once and scans the gallery, a few photos at a time.
  /// [action] runs first, such as picking a photo for the subject [target].
  Future<void> sync([String? action, String? target]) async {
    if (isScanning) {
      scanAgain = true;
      return;
    }
    setState(() {
      isScanning = true;
      warning = null;
    });
    try {
      if (!initialized) {
        final settings = jsonDecode(
          await platformChannel.invokeMethod('settings'),
        );
        if (!mounted) return;
        subjectNames = List<String>.from(settings['names'] ?? []);
        slots = List<Slot>.from(settings['slots'] ?? []);
        final rawFolders = settings['folders'];
        if (rawFolders is Map) {
          folders = {
            // Saved order: the newest folder is the last one.
            for (final MapEntry(:key, :value) in rawFolders.entries)
              if (subjectNames.contains(key) && value is String) key: value,
          };
        }
        final rawStyles = settings['covers'];
        if (rawStyles is Map) {
          coverStyles = {
            for (final n in subjectNames)
              if (rawStyles[n] is Map) n: CoverStyle.fromJson(rawStyles[n]),
          };
        }
        setState(() => initialized = true);
      }
      if (action != null) await platformChannel.invokeMethod(action, target);
      // Retry failed sources on the next sync, not in every batch of this one.
      final failedSources = <String>{};
      do {
        scanAgain = false;
        final data = await platformChannel.invokeMethod('scan', {
          'slots': slots,
          'skipSources': failedSources.toList(),
        });
        if (!mounted || !isForeground) break;

        photoAccess = data['access'];
        remainingPhotos = data['remaining'];
        items = List<Map>.from(data['items'])
          ..sort((a, b) => b['time'].compareTo(a['time']));
        thumbnails.retain(items.map(photoKey).toSet());
        pickedPhotoIds.retainAll({
          for (final p in items)
            if (p['state'] == 1) p['id'],
        });
        if (isStarting) {
          // Decode only the first visible photos while the entrance plays.
          final first = [
            ...items.where((p) => p['state'] == 1).take(3),
            ...items.where((p) => p['state'] == 2).take(4),
          ];
          for (final p in first) {
            unawaited(warmThumbnail(p));
          }
        }
        failedSources.addAll(
          List<String>.from(data['failedSources'] ?? const <String>[]),
        );
        if (data['errors'] > 0) warning = 'Algunas fotos no se pudieron abrir.';
        setState(() => isStarting = false);
        if (remainingPhotos > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      } while (mounted && isForeground && (remainingPhotos > 0 || scanAgain));
    } catch (_) {
      warning = 'No se pudo abrir la galería. Inténtalo de nuevo.';
    }
    if (mounted) {
      setState(() {
        isScanning = false;
        isStarting = false;
        if (warning != null) brandFinished = true;
      });
    }
  }

  /// Decodes a photo ahead of time, so it is ready when shown.
  Future<void> warmThumbnail(Map p) async {
    final bytes = await thumbnails.get(photoKey(p));
    if (bytes != null && mounted && isForeground) {
      await precacheImage(MemoryImage(bytes), context, onError: (_, _) {});
    }
  }

  PhotoImage photoImage(Map p, {bool large = false}) => PhotoImage(
    p['src'],
    key: ValueKey(photoKey(p)),
    version: p['version'] as int? ?? 0,
    cache: thumbnails,
    large: large,
  );

  DateTime photoDate(Map p) => DateTime.fromMillisecondsSinceEpoch(p['time']);

  /// The subject chosen by hand, or the one whose class was being taught.
  String photoSubject(Map p) => p['fixed']
      ? p['tag']
      : p['time'] == 0
      ? ''
      : (p['suggested'] as String? ?? subjectAt(photoDate(p), slots));
  String subjectLabel(String name) => name.isEmpty ? 'Sin materia' : name;

  /// [footer] stays in sight below the scrolling content.
  Future<T?> showSheet<T>(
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

  void showMessage(
    String text, {
    NoticeKind kind = NoticeKind.success,
    VoidCallback? onUndo,
  }) => showTopNotice(context, text, kind: kind, onUndo: onUndo);

  /// Asks before doing something that loses data.
  Future<bool> confirmDestructive({
    required String title,
    required Widget content,
    required String confirmLabel,
    String cancelLabel = 'Cancelar',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: content,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancelLabel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.dangerFill,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ) ??
      false;

  /// Everything that is stored, with the given changes applied.
  String settingsJson(
    List<String> updatedNames,
    List<Slot> updatedSlots, [
    Map<String, CoverStyle>? updatedStyles,
    Map<String, String>? updatedFolders,
  ]) => jsonEncode({
    'names': updatedNames,
    'slots': updatedSlots,
    'covers': (updatedStyles ?? coverStyles).map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'folders': updatedFolders ?? folders,
  });
  List<Color> subjectColors(String name) => coverColorsFor(
    name,
    index: subjectNames.indexOf(name),
    style: coverStyles[name],
  );

  List<Slot> get visibleWeekSlots => slotsForWeek(slots, calendarWeek);

  Set<int> scheduledDays(String name) => {
    for (final s in slots)
      if (s['name'] == name) s['day'] as int,
  };

  void openView(String? name) => setState(() => currentView = name);

  /// Implemented by [_ClassForm]; subjects also open it.
  Future<void> editClass([Slot? old, int? day, int? minute]);
}

class _AlbumScreenState extends _AlbumScreenBase
    with
        _Folders,
        _Subjects,
        _ClassForm,
        _ScheduleImport,
        _SchedulePage,
        _Photos,
        _Review {
  Widget emptyState() => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Center(child: SizedBox(width: 144, child: NotebookCover('Quaterno'))),
        const SizedBox(height: 22),
        TitleText('Tus fotos de clase, juntas.', 26),
        const SizedBox(height: 10),
        BodyText(
          'Quaterno busca apuntes de tu horario de clase, con 15 minutos de margen. No sube tus fotos a internet.',
        ),
        const SizedBox(height: 24),
        AppButton(
          'Elegir acceso a fotos',
          isScanning ? null : () => sync('allow'),
          icon: Icons.photo_library_outlined,
          primary: true,
        ),
        const SizedBox(height: 12),
        AppButton(
          'Importar una foto',
          isScanning ? null : () => sync('pick'),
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
      key: ValueKey(isStarting || (!brandFinished && warning == null)),
      child: buildPage(context),
    ),
  );

  /// The current screen: header, content, main button and dock.
  Widget buildPage(BuildContext context) {
    // A short, one-time entrance can finish even when the first scan is fast.
    // On a load error, show the error immediately instead.
    if (isStarting || (!brandFinished && warning == null)) {
      return StartupScreen(
        ready: widget.entranceReady,
        onComplete: () {
          if (mounted && !brandFinished) setState(() => brandFinished = true);
        },
      );
    }
    final album = items.where((p) => p['state'] == 2).toList();
    final review = items.where((p) => p['state'] == 1).toList();
    final home = tabIndex == 0 && currentView == null;
    final folder = tabIndex == 1 ? openFolder : null;
    final heading = currentView == null
        ? folder ?? ['Tus apuntes', 'Materias', 'Tu horario'][tabIndex]
        : currentView == reviewView
        ? 'Por revisar'
        : subjectLabel(currentView!);
    final subjects = folder != null
        ? subjectNames.where((n) => folders[n] == folder).toList()
        : [...looseSubjects, if (album.any((p) => photoSubject(p) == '')) ''];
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
        canPop: currentView == null && folder == null,
        onPopInvokedWithResult: (ok, _) {
          if (ok) return;
          setState(() {
            if (isSelecting) {
              pickedPhotoIds.clear();
            } else if (currentView != null) {
              currentView = null;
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
                      if (isSelecting) ...[
                        ActionIconButton(
                          Icons.close_rounded,
                          'Cancelar selección',
                          () => setState(pickedPhotoIds.clear),
                        ),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              countLabel(
                                pickedPhotoIds.length,
                                'elegida',
                                'elegidas',
                              ),
                              style: TextStyle(
                                color: textColor,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ] else if (currentView != null || folder != null)
                        ActionIconButton(
                          Icons.arrow_back_rounded,
                          'Volver',
                          () => currentView != null
                              ? openView(null)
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
                                  ? StartupScreen.mint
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
                              color: textColor,
                              fontFamily: 'SpaceGrotesk',
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.8,
                            ),
                          ),
                        ),
                      ],
                      if ((currentView != null || folder != null) &&
                          !isSelecting)
                        const Spacer(),
                      if (folder != null && currentView == null)
                        folderMenu(folder),
                      if (widget.onToggleTheme != null &&
                          currentView == null &&
                          folder == null) ...[
                        ActionIconButton(
                          palette.dark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          palette.dark ? 'Modo Papel' : 'Modo Tinta',
                          () => widget.onToggleTheme!(palette.dark),
                        ),
                        const SizedBox(width: 4),
                      ],

                      if (home) ...[
                        ActionIconButton(
                          Icons.add_photo_alternate_outlined,
                          'Importar foto',
                          isScanning ? null : () => sync('pick'),
                        ),
                        const SizedBox(width: 2),
                        ActionIconButton(
                          Icons.sync_rounded,
                          'Sincronizar',
                          isScanning ? null : sync,
                        ),
                      ],

                      if (currentView != null &&
                          currentView != reviewView &&
                          currentView!.isNotEmpty)
                        ActionIconButton(
                          Icons.edit_outlined,
                          'Editar materia',
                          () => editSubject(currentView),
                        ),
                    ],
                  ),
                ),
                if (isScanning)
                  LinearProgressIndicator(
                    minHeight: 2,
                    color: accentColor,
                    backgroundColor: borderColor,
                  ),
                Expanded(
                  child: currentView == null && tabIndex == 2
                      ? buildSchedulePage()
                      : ListView(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            14,
                            20,
                            currentView == null && tabIndex == 1 ? 90 : 26,
                          ),
                          key: ValueKey('$tabIndex:$folder:$currentView'),
                          children: [
                            if (currentView != null &&
                                currentView != reviewView &&
                                currentView!.isNotEmpty)
                              subjectHeader(
                                currentView!,
                                album
                                    .where(
                                      (p) => photoSubject(p) == currentView,
                                    )
                                    .length,
                              )
                            else
                              TitleText(heading, 30),
                            const SizedBox(height: 8),
                            if (warning != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: BodyText(warning!),
                              ),
                            if (isScanning)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: BodyText(
                                  remainingPhotos > 0
                                      ? 'Quedan $remainingPhotos fotos por analizar.'
                                      : 'Buscando apuntes…',
                                ),
                              ),
                            if (currentView != null) ...[
                              if (currentView != reviewView &&
                                  currentView!.isNotEmpty)
                                subjectSchedule(currentView!),
                              if (currentView == reviewView) ...[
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
                                          color: accentColor,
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
                                            TitleText('Fotos pendientes', 17),
                                            BodyText(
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
                              if (currentView != reviewView) ...[
                                const SizedBox(height: 13),
                                TitleText('Apuntes', 22),
                                const SizedBox(height: 10),
                              ],
                              if (!isScanning &&
                                  (currentView == reviewView
                                      ? review.isEmpty
                                      : !album.any(
                                          (p) => photoSubject(p) == currentView,
                                        )))
                                SurfaceCard(
                                  child: Column(
                                    children: [
                                      Icon(
                                        currentView == reviewView
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.auto_stories_outlined,
                                        color: accentColor,
                                        size: 42,
                                      ),
                                      const SizedBox(height: 12),
                                      TitleText(
                                        currentView == reviewView
                                            ? 'Todo revisado.'
                                            : 'Tu cuaderno está listo',
                                        19,
                                      ),
                                      if (currentView != reviewView) ...[
                                        const SizedBox(height: 6),
                                        BodyText('Tus fotos aparecerán aquí.'),
                                      ],
                                    ],
                                  ),
                                ),
                              if (currentView != reviewView) ...[
                                const SizedBox(height: 12),
                                AppButton(
                                  'Agregar foto',
                                  isScanning
                                      ? null
                                      : () => sync('pick', currentView),
                                  icon: Icons.add_photo_alternate_outlined,
                                  primary: true,
                                ),
                              ],
                              ...photoGallery(
                                currentView == reviewView
                                    ? review
                                    : album
                                          .where(
                                            (p) =>
                                                photoSubject(p) == currentView,
                                          )
                                          .toList(),
                                previewHero: currentView != reviewView,
                              ),
                            ] else if (home) ...[
                              BodyText(formatDay(DateTime.now())),
                              const SizedBox(height: 10),
                              if (photoAccess == 0 && !isScanning) ...[
                                const SizedBox(height: 12),
                                emptyState(),
                              ],
                              if (photoAccess == 1)
                                AppButton(
                                  'Acceso limitado · Cambiar',
                                  isScanning ? null : () => sync('allow'),
                                  icon: Icons.photo_library_outlined,
                                ),
                              if (review.isNotEmpty) ...[
                                reviewCard(review),
                                const SizedBox(height: 10),
                              ],
                              if (album.isEmpty &&
                                  photoAccess != 0 &&
                                  !isScanning) ...[
                                const SizedBox(height: 16),
                                SurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      TitleText(
                                        'Tu próximo apunte empieza aquí',
                                        22,
                                      ),
                                      const SizedBox(height: 10),
                                      BodyText(
                                        slots.isEmpty
                                            ? 'Agrega tu horario para encontrar fotos de clase automáticamente.'
                                            : 'Solo buscamos fotos de clase, hasta 15 minutos antes o después.',
                                      ),
                                      const SizedBox(height: 18),
                                      AppButton(
                                        'Sincronizar fotos',
                                        sync,
                                        primary: true,
                                        icon: Icons.sync_rounded,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              ...photoGallery(album),
                            ] else if (tabIndex == 1) ...[
                              BodyText(
                                folder != null
                                    ? countLabel(
                                        subjects.length,
                                        'materia',
                                        'materias',
                                      )
                                    : '${countLabel(subjectNames.length, 'materia', 'materias')} en tu biblioteca',
                              ),
                              const SizedBox(height: 16),

                              if (subjects.isEmpty && initialized)
                                SurfaceCard(
                                  child: BodyText(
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
                                        child: subjectCard(
                                          subjects[i],
                                          album
                                              .where(
                                                (p) =>
                                                    photoSubject(p) ==
                                                    subjects[i],
                                              )
                                              .toList(),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: i + 1 < subjects.length
                                            ? subjectCard(
                                                subjects[i + 1],
                                                album
                                                    .where(
                                                      (p) =>
                                                          photoSubject(p) ==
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
                                  TitleText('Carpetas', 20),
                                  const SizedBox(height: 12),
                                  for (final f in {
                                    ...folders.values,
                                  }.toList().reversed)
                                    folderTile(f),
                                ],
                                if (looseSubjects.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  AppButton(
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
          floatingActionButton:
              currentView != null || folder != null || tabIndex == 0
              ? null
              : tabIndex == 2 && editingSchedule
              ? MorphingButton(
                  icon: Icons.check_rounded,
                  tooltip: 'Listo',
                  label: 'Listo',
                  onTap: () => setState(() => editingSchedule = false),
                )
              : MorphingButton(
                  icon: Icons.add_rounded,
                  tooltip: tabIndex == 1 ? 'Nueva materia' : 'Agregar',
                  onTap: !initialized || (tabIndex == 2 && importingSchedule)
                      ? null
                      : tabIndex == 1
                      ? editSubject
                      : addSchedule,
                ),
          bottomNavigationBar: isSelecting
              ? pickedBar()
              : BottomDock(
                  selected: tabIndex,
                  onSelect: (i) => setState(() {
                    currentView = null;
                    openFolder = null;
                    tabIndex = i;
                    editingSchedule = false;
                  }),
                ),
        ),
      ),
    );
  }
}
