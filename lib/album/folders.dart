part of '../album.dart';

/// Folders of subjects, and deleting subjects.
mixin _Folders on _AlbumBase {
  Future<void> saveFolders(
    Map<String, String> newFolders,
    List<Slot> newSlots,
    String message,
  ) async {
    final before = (slots: slots, folders: folders);
    Future<void> apply(Map<String, String> map, List<Slot> list) async {
      await channel.invokeMethod(
        'save',
        settingsJson(names, list, styles, map),
      );
      if (!mounted) return;
      setState(() {
        slots = list;
        folders = map;
        if (!map.containsValue(openFolder)) openFolder = null;
      });
      unawaited(sync());
    }

    try {
      await apply(newFolders, newSlots);
      if (!mounted) return;
      showTopNotice(
        context,
        message,
        onUndo: () async {
          try {
            await apply(before.folders, before.slots);
          } catch (_) {
            if (mounted) {
              showTopNotice(
                context,
                'No se pudo deshacer. Inténtalo de nuevo.',
              );
            }
          }
        },
      );
    } catch (_) {
      if (mounted) {
        showTopNotice(
          context,
          'No se pudo guardar el cambio. Inténtalo de nuevo.',
        );
      }
    }
  }

  /// Creates a folder, edits [folder], or puts [only] in a new or existing one.
  Future<void> editFolder({String? folder, String? only}) async {
    final existing = {...folders.values};
    final options = [
      if (only == null)
        for (final n in names)
          if (folders[n] == null || folders[n] == folder) n,
    ];
    final chosen = {
      ?only,
      if (folder != null) ...options.where((n) => folders[n] == folder),
    };
    final suggested = semesterName(DateTime.now());
    final input = TextEditingController(
      text: folder ?? (existing.contains(suggested) ? '' : suggested),
    );
    bool finish = false;
    bool isTaken(String draft) =>
        only == null &&
        existing.any(
          (f) => f != folder && f.toLowerCase() == draft.toLowerCase(),
        );
    final confirmed = await sheet<bool>(
      (update) {
        final draft = input.text.trim();
        final taken = isTaken(draft);
        final entering = chosen.where((n) => folders[n] == null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: title(
                    only != null
                        ? 'Guardar en carpeta'
                        : folder == null
                        ? 'Crear carpeta'
                        : 'Editar carpeta',
                    26,
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: muted),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('folder-name'),
              controller: input,
              maxLength: 32,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => update(() {}),
              decoration: InputDecoration(
                labelText: 'Nombre de la carpeta',
                hintText: 'Ej. $suggested',
                errorMaxLines: 3,
                errorText: taken
                    ? 'Ya tienes una carpeta con ese nombre.'
                    : null,
              ),
            ),
            if (only != null && existing.isNotEmpty) ...[
              note('O elige una que ya tienes:'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in existing)
                    ChoiceChip(
                      label: Text(f),
                      selected: f == draft,
                      onSelected: (_) => update(() => input.text = f),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (only == null) ...[
              note('Marca las materias que van adentro.'),
              // Subjects in other folders are not offered.
              for (final (heading, group) in [
                (
                  'En esta carpeta',
                  options.where((n) => folders[n] != null).toList(),
                ),
                ('Afuera', options.where((n) => folders[n] == null).toList()),
              ])
                if (group.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      title(heading, 17),
                      if (group.length > 1)
                        TextButton(
                          onPressed: () => update(
                            () => chosen.containsAll(group)
                                ? chosen.removeAll(group)
                                : chosen.addAll(group),
                          ),
                          child: Text(
                            chosen.containsAll(group)
                                ? 'Desmarcar todas'
                                : 'Marcar todas',
                          ),
                        ),
                    ],
                  ),
                  for (final n in group)
                    CheckboxListTile(
                      value: chosen.contains(n),
                      contentPadding: EdgeInsets.zero,
                      activeColor: blue,
                      secondary: SizedBox(
                        width: 48,
                        // The whole cover scaled down, not a cover laid out small.
                        child: FittedBox(
                          child: SizedBox(
                            width: 150,
                            child: NotebookCover(
                              n,
                              colorIndex: names.indexOf(n),
                              style: styles[n],
                            ),
                          ),
                        ),
                      ),
                      title: Text(
                        n,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onChanged: (_) => update(() {
                        if (!chosen.remove(n)) chosen.add(n);
                      }),
                    ),
                ],
            ],
            if (entering.any(hasClasses))
              SwitchListTile(
                value: finish,
                contentPadding: EdgeInsets.zero,
                activeThumbColor: blue,
                title: Text(
                  'Ya terminaron sus clases',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                subtitle: note('Dejan de salir en el horario después de hoy.'),
                onChanged: (value) => update(() => finish = value),
              ),
          ],
        );
      },
      footer: () {
        final draft = input.text.trim();
        return tap(
          chosen.isEmpty
              ? 'Elige al menos una materia'
              : folder == null && only == null
              ? 'Crear carpeta'
              : 'Guardar',
          chosen.isEmpty || draft.isEmpty || isTaken(draft)
              ? null
              : () => Navigator.pop(context, true),
          icon: Icons.folder_outlined,
          primary: true,
        );
      },
    );
    final draft = input.text.trim();
    if (confirmed != true || !mounted) return;
    // Typing the name of an existing folder uses that folder.
    final target = only == null
        ? draft
        : existing.firstWhere(
            (f) => f.toLowerCase() == draft.toLowerCase(),
            orElse: () => draft,
          );
    final entering = {...chosen.where((n) => folders[n] == null)};
    final updated = {
      for (final MapEntry(:key, :value) in folders.entries)
        if (folder == null || value != folder)
          key: value
        else if (chosen.contains(key))
          key: target,
      for (final n in entering) n: target,
    };
    if (openFolder != null && openFolder == folder) openFolder = target;
    await saveFolders(
      updated,
      finish ? endClasses(slots, entering, DateTime.now()) : slots,
      only != null
          ? '$only: en la carpeta $target'
          : folder == null
          ? 'Carpeta $target creada'
          : 'Carpeta $target guardada',
    );
  }

  /// Deletes a folder, and its subjects only if that is chosen.
  Future<void> deleteFolder(String folder) async {
    final inside = {...names.where((n) => folders[n] == folder)};
    final one = inside.length == 1;
    final choice = await sheet<bool>(
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title('¿Borrar la carpeta $folder?', 24),
          const SizedBox(height: 8),
          note(
            one
                ? 'Tiene 1 materia. Elige qué hacer con ella.'
                : 'Tiene ${inside.length} materias. Elige qué hacer con ellas.',
          ),
          const SizedBox(height: 18),
          tap(
            one ? 'Sacar la materia' : 'Sacar las materias',
            () => Navigator.pop(context, false),
            icon: Icons.drive_file_move_outline,
            primary: true,
          ),
          const SizedBox(height: 10),
          tap(
            one ? 'Borrar también la materia' : 'Borrar también las materias',
            () => Navigator.pop(context, true),
            icon: Icons.delete_outline_rounded,
            danger: true,
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice) return deleteSubjects(inside, folder: folder);
    await saveFolders(
      {...folders}..removeWhere((_, value) => value == folder),
      slots,
      'Carpeta $folder borrada',
    );
  }

  Future<void> deleteSubjects(Set<String> gone, {String? folder}) async {
    if (busy) {
      // Photos still loading would be left out.
      showTopNotice(context, 'Espera a que terminen de cargar tus fotos.');
      return;
    }
    final photos = items
        .where((p) => p['state'] == 2 && gone.contains(subject(p)))
        .toList();
    final classes = slots.where((s) => gone.contains(s['name'])).length;
    final what = gone.length == 1 ? gone.single : '${gone.length} materias';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: palette.surface,
        title: Text('¿Borrar $what?'),
        content: Text(
          [
            if (gone.length > 1) '${gone.join(', ')}.',
            if (classes > 0)
              classes == 1
                  ? 'Se quita 1 clase del horario.'
                  : 'Se quitan $classes clases del horario.',
            if (photos.isNotEmpty)
              photos.length == 1
                  ? '1 foto pasa a Sin materia.'
                  : '${photos.length} fotos pasan a Sin materia.',
            'Los originales no se borran. Esto no se puede deshacer.',
          ].join(' '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.dangerFill,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final updatedNames = names.where((n) => !gone.contains(n)).toList();
    final updatedSlots = slots.where((s) => !gone.contains(s['name'])).toList();
    final updatedFolders = {...folders}
      ..removeWhere((key, _) => gone.contains(key));
    // Default colors depend on the position: keep the ones the others had.
    final updatedStyles = {
      ...styles,
      for (final (i, n) in names.indexed)
        if (updatedNames.indexOf(n) != i && styles[n]?.colorIndex == null)
          n: CoverStyle(
            colorIndex: i % 4,
            art: styles[n]?.art,
            photo: styles[n]?.photo,
          ),
    }..removeWhere((key, _) => gone.contains(key));
    try {
      await channel.invokeMethod('deleteSubjects', {
        'names': [...gone],
        'ids': [for (final p in photos) p['id']],
        'settings': settingsJson(
          updatedNames,
          updatedSlots,
          updatedStyles,
          updatedFolders,
        ),
      });
      if (!mounted) return;
      final ids = {for (final p in photos) p['id']};
      setState(() {
        names = updatedNames;
        slots = updatedSlots;
        styles = updatedStyles;
        folders = updatedFolders;
        if (!folders.containsValue(openFolder)) openFolder = null;
        if (gone.contains(view)) view = null;
        items = [
          for (final p in items)
            ids.contains(p['id']) ? {...p, 'fixed': true, 'tag': ''} : p,
        ];
      });
      showTopNotice(
        context,
        folder != null
            ? 'Carpeta $folder y sus materias borradas'
            : 'Materia borrada: $what',
      );
      unawaited(sync());
    } catch (_) {
      if (mounted) {
        showTopNotice(context, 'No se pudo borrar. Inténtalo de nuevo.');
      }
    }
  }

  Widget folderMenu(String folder) => PopupMenuButton<bool>(
    tooltip: 'Opciones de $folder',
    icon: Icon(Icons.more_vert_rounded, color: ink),
    color: palette.surface,
    onSelected: (edit) =>
        edit ? editFolder(folder: folder) : deleteFolder(folder),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: true,
        child: ListTile(
          leading: Icon(Icons.edit_outlined, color: ink),
          title: Text('Editar carpeta', style: TextStyle(color: ink)),
        ),
      ),
      PopupMenuItem(
        value: false,
        child: ListTile(
          leading: Icon(Icons.delete_outline_rounded, color: palette.danger),
          title: Text(
            'Borrar carpeta',
            style: TextStyle(color: palette.danger),
          ),
        ),
      ),
    ],
  );

  Widget folderTile(String folder) {
    final inside = names.where((n) => folders[n] == folder).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          leading: Icon(Icons.folder_rounded, color: blue, size: 34),
          title: Text(
            folder,
            style: TextStyle(color: ink, fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            '${inside.length} ${inside.length == 1 ? 'materia' : 'materias'}',
            style: TextStyle(color: muted),
          ),
          trailing: folderMenu(folder),
          onTap: () {
            touchFeedback();
            setState(() => openFolder = folder);
          },
        ),
      ),
    );
  }
}
