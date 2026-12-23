part of 'album_screen.dart';

/// Photo grid, full screen viewer and saving their subjects.
mixin _Photos on _AlbumScreenBase {
  /// Picks the subject of a photo.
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
                SheetHeader('Elegir materia', size: 26),
                const SizedBox(height: 8),
                BodyText('Al elegir una materia, se guardará el apunte ahí.'),
                const SizedBox(height: 12),
                for (final n in [
                  ...subjectNames.where(
                    (n) => n == current || activeSubjects.contains(n),
                  ),
                  '',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Material(
                      borderRadius: BorderRadius.circular(16),
                      color: n == current ? palette.tint : backgroundColor,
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
                          subjectLabel(n),
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: n == current
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: accentColor,
                              )
                            : Icon(
                                Icons.chevron_right_rounded,
                                color: secondaryColor,
                              ),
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

  /// Full screen viewer, to go through the photos and classify them.
  Future<void> openPhotoViewer(Map p) async {
    final reviewing = p['state'] == 1;
    final sourceSubject = currentView;
    final candidates = items.where((item) {
      if (reviewing) return item['state'] == 1;
      return item['state'] == 2 &&
          (sourceSubject == null || photoSubject(item) == sourceSubject);
    }).toList();
    if (!candidates.any((item) => item['id'] == p['id'])) candidates.add(p);
    Map shown = p;
    bool saving = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (context, update) {
            final suggested = photoSubject(shown);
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
              hideTopNotice();
              update(() => saving = true);
              final saved = await persistPhotoTags(
                [previous],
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
                    // In review, go back to decide on it again.
                    if (reviewing || shown['id'] == previous['id']) {
                      shown = previous;
                    }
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
                  reviewing ||
                  value == hiddenTag ||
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
                                          : formatDay(photoDate(shown)),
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
                                SwipeablePhoto(
                                  key: ValueKey(shown['id']),
                                  onPrevious: current > 0 && !saving
                                      ? () => select(current - 1)
                                      : null,
                                  onNext:
                                      current < candidates.length - 1 && !saving
                                      ? () => select(current + 1)
                                      : null,
                                  child: Center(
                                    child: photoImage(shown, large: true),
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
                                        child: photoImage(item),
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
                                  TitleText('¿Es un apunte?', 24),
                                  const SizedBox(height: 6),
                                  BodyText(
                                    'Guárdalo o déjalo fuera de Quaterno.',
                                  ),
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
                                              color: secondaryColor,
                                              fontSize: 12,
                                            ),
                                          ),
                                          Text(
                                            subjectLabel(suggested),
                                            style: TextStyle(
                                              color: textColor,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 17,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (reviewing)
                                      TextButton(
                                        onPressed: saving
                                            ? null
                                            : () async {
                                                final value =
                                                    await chooseSubject(
                                                      ctx,
                                                      suggested,
                                                    );
                                                if (ctx.mounted &&
                                                    context.mounted &&
                                                    value != null) {
                                                  await applyInViewer(value);
                                                }
                                              },
                                        child: const Text('Otra materia'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                AppButton(
                                  reviewing
                                      ? 'Guardar apunte'
                                      : 'Cambiar materia',
                                  saving
                                      ? null
                                      : () async {
                                          if (reviewing) {
                                            await applyInViewer(suggested);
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
                                          await applyInViewer(hiddenTag);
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
                                    foregroundColor: secondaryColor,
                                    minimumSize: const Size(48, 48),
                                  ),
                                ),
                                Text(
                                  'La foto original no se borra.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: secondaryColor,
                                    fontSize: 11,
                                  ),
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
  }

  /// Shows the result at once; the next scan confirms it in the background.
  void replacePhotos(List<Map> before, List<Map> after) {
    if (!mounted) return;
    final ids = {for (final p in before) p['id']};
    setState(() {
      pickedPhotoIds.removeAll(ids);
      if (isForeground) {
        items = [...items.where((p) => !ids.contains(p['id'])), ...after]
          ..sort((a, b) => b['time'].compareTo(a['time']));
      }
    });
    unawaited(sync());
  }

  /// Saves photos under [tag], or each one under its suggested subject if null.
  Future<bool> persistPhotoTags(
    List<Map> photos,
    String? tag, {
    VoidCallback? onUndo,
  }) async {
    final done = <Map>[];
    try {
      for (final p in photos) {
        await platformChannel.invokeMethod('tag', {
          'id': p['id'],
          'tag': tag ?? photoSubject(p),
        });
        done.add(p);
      }
    } catch (_) {
      // The message below says how many were left.
    }
    if (done.isEmpty) {
      if (mounted) {
        showMessage(
          'No se pudo guardar el cambio. Inténtalo de nuevo.',
          kind: NoticeKind.error,
        );
      }
      return false;
    }
    final hidden = tag == hiddenTag;
    final where = {for (final p in done) tag ?? photoSubject(p)};
    replacePhotos(done, [
      if (!hidden)
        for (final p in done)
          {...p, 'state': 2, 'fixed': true, 'tag': tag ?? photoSubject(p)},
    ]);
    if (!mounted) return true;
    final count = done.length;
    showMessage(
      count < photos.length
          ? 'Solo se guardaron $count de ${photos.length}. Intenta con las demás.'
          : hidden
          ? count == 1
                ? 'Oculta de Quaterno. Original intacto.'
                : '$count fotos ocultas. Originales intactos.'
          : '${count == 1 ? 'Guardado' : '$count fotos guardadas'}${where.length == 1 ? ' en ${subjectLabel(where.single)}' : ''}',
      kind: count < photos.length ? NoticeKind.warning : NoticeKind.success,
      onUndo: () async {
        final undone = <Map>[];
        try {
          for (final p in done) {
            await platformChannel.invokeMethod('tag', {
              'id': p['id'],
              'tag': p['fixed'] ? p['tag'] : null,
            });
            undone.add(p);
          }
          onUndo?.call();
        } catch (_) {
          if (mounted) {
            showMessage(
              'No se pudo deshacer. Inténtalo de nuevo.',
              kind: NoticeKind.error,
            );
          }
        }
        if (undone.isNotEmpty) replacePhotos(undone, undone);
      },
    );
    return true;
  }

  /// Chooses all the given photos, or none if they were all chosen.
  void togglePicked(Iterable<Map> photos) {
    if (savingPicked) return;
    final ids = {for (final p in photos) p['id']};
    touchFeedback();
    setState(() {
      if (pickedPhotoIds.containsAll(ids)) {
        pickedPhotoIds.removeAll(ids);
      } else {
        pickedPhotoIds.addAll(ids);
      }
    });
  }

  /// A photo in the grid; a long press starts choosing several.
  Widget photoTile(Map p, {bool hero = false}) {
    final name = subjectLabel(photoSubject(p));
    final colors = subjectColors(photoSubject(p));
    final reviewing = currentView == reviewView;
    final chosen = reviewing && pickedPhotoIds.contains(p['id']);
    return Semantics(
      button: true,
      selected: isSelecting ? chosen : null,
      label: isSelecting ? 'Elegir foto de $name' : 'Abrir foto de $name',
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
            if (isSelecting) return togglePicked([p]);
            touchFeedback();
            openPhotoViewer(p);
          },
          onLongPress: reviewing ? () => togglePicked([p]) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: hero ? 1.58 : 1.08,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedPadding(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 120),
                      padding: EdgeInsets.all(chosen ? 9 : 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(hero ? 23 : 16),
                        child: photoImage(p),
                      ),
                    ),
                    if (isSelecting)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: chosen
                                ? accentColor
                                : const Color(0x66171b2b),
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: chosen
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                )
                              : null,
                        ),
                      ),
                  ],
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
                          color: textColor,
                          fontSize: hero ? 16 : 13,
                        ),
                      ),
                    ),
                    if (p['time'] != 0 && hero)
                      Text(
                        formatTime(
                          photoDate(p).hour * 60 + photoDate(p).minute,
                        ),
                        style: TextStyle(color: secondaryColor, fontSize: 12),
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

  /// Photos grouped by day.
  List<Widget> photoGallery(List<Map> photos, {bool previewHero = true}) {
    final groups = <String, List<Map>>{};
    for (final p in photos) {
      groups
          .putIfAbsent(
            p['time'] == 0
                ? 'Sin fecha'
                : DateUtils.isSameDay(photoDate(p), DateTime.now())
                ? 'Hoy'
                : formatDay(photoDate(p)),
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
              Expanded(child: TitleText(entry.key, 19)),
              Text(
                countLabel(list.length, 'foto', 'fotos'),
                style: TextStyle(color: secondaryColor, fontSize: 13),
              ),
              if (currentView == reviewView)
                ActionIconButton(
                  pickedPhotoIds.containsAll([for (final p in list) p['id']])
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  'Elegir fotos: ${entry.key}',
                  () => togglePicked(list),
                ),
            ],
          ),
        ),
      );
      if (previewHero && (result.length == 1 || list.length.isOdd)) {
        result.add(photoTile(list.removeAt(0), hero: true));
      }
      for (int i = 0; i < list.length; i += 2) {
        result.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: photoTile(list[i])),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < list.length
                    ? photoTile(list[i + 1])
                    : const SizedBox(),
              ),
            ],
          ),
        );
      }
    }
    return result;
  }
}
