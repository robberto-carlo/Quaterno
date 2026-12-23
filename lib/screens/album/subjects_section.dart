part of 'album_screen.dart';

/// Subject form, covers and header.
mixin _Subjects on _Folders {
  /// Form to create a subject, or edit [old]. Returns its name.
  Future<String?> editSubject([String? old]) async {
    String draft = old ?? '';
    CoverStyle? cover = coverStyles[old];
    bool coverChanged = false;
    final result = await showSheet<Object>((update) {
      final taken = subjectNames
          .where((n) => n != old && n.toLowerCase() == draft.toLowerCase())
          .firstOrNull;
      final valid = draft.isNotEmpty && draft != hiddenTag && taken == null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            old == null ? 'Nueva materia' : 'Editar materia',
            size: 27,
          ),
          Center(
            child: SizedBox(
              width: 140,
              child: NotebookCover(
                draft.isEmpty ? 'Quaterno' : draft,
                colorIndex: old == null
                    ? subjectNames.length
                    : subjectNames.indexOf(old),
                style: cover,
              ),
            ),
          ),
          Center(
            child: TextButton.icon(
              key: const ValueKey('choose-cover'),
              onPressed: () async {
                final selected = await showSheet<CoverChoice>(
                  (_) => CoverPicker(
                    name: draft.isEmpty ? 'Quaterno' : draft,
                    index: old == null
                        ? subjectNames.length
                        : subjectNames.indexOf(old),
                    initial: cover,
                    pickPhoto: () =>
                        platformChannel.invokeMethod<Uint8List>('pickCover'),
                  ),
                );
                if (selected != null && mounted) {
                  update(() {
                    cover = selected.style;
                    coverChanged = true;
                  });
                }
              },
              icon: Icon(
                Icons.collections_outlined,
                size: 18,
                color: accentColor,
              ),
              label: Text(
                'Cambiar portada',
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                ),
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
            decoration: InputDecoration(
              labelText: 'Nombre de la materia',
              hintText: 'Ej. Álgebra lineal',
              errorMaxLines: 3,
              errorText: taken == null
                  ? null
                  : folders[taken] == null
                  ? 'Ya tienes una materia con ese nombre.'
                  : 'Ya tienes esa materia en la carpeta ${folders[taken]}.',
            ),
          ),
          AppButton(
            old == null ? 'Crear materia' : 'Guardar cambios',
            valid && (draft != old || coverChanged)
                ? () => Navigator.pop(context, draft)
                : null,
            primary: true,
          ),
          if (old != null) ...[
            const SizedBox(height: 10),
            AppButton(
              folders.containsKey(old)
                  ? 'Regresar a mis materias'
                  : 'Guardar en carpeta',
              () => Navigator.pop(context, #folder),
              icon: folders.containsKey(old)
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
            ),
            const SizedBox(height: 10),
            AppButton(
              'Borrar materia',
              () => Navigator.pop(context, #delete),
              icon: Icons.delete_outline_rounded,
              danger: true,
            ),
          ],
        ],
      );
    });
    if (result == null || !mounted) return null;
    if (old != null && result == #delete) {
      await deleteSubjects({old});
      return null;
    }
    if (old != null && result == #folder) {
      if (folders.containsKey(old)) {
        await saveFolders(
          {...folders}..remove(old),
          slots,
          '$old: de vuelta en Materias',
        );
      } else {
        await editFolder(only: old);
      }
      return null;
    }
    final name = result as String;
    final updatedStyles = {...coverStyles};
    if (old != null) updatedStyles.remove(old);
    if (cover != null) updatedStyles[name] = cover!;
    final updatedFolders = {
      for (final MapEntry(:key, :value) in folders.entries)
        key == old ? name : key: value,
    };
    if (old == null) {
      final updatedNames = [...subjectNames, name];
      try {
        await platformChannel.invokeMethod(
          'save',
          settingsJson(updatedNames, slots, updatedStyles),
        );
        if (!mounted) return null;
        setState(() {
          subjectNames = updatedNames;
          coverStyles = updatedStyles;
        });
      } catch (_) {
        if (mounted) {
          showMessage(
            'No se pudo crear la materia. Inténtalo de nuevo.',
            kind: NoticeKind.error,
          );
        }
        return null;
      }
    } else {
      final updatedNames = subjectNames
          .map((n) => n == old ? name : n)
          .toList();
      final updatedSlots = slots
          .map(
            (s) => s['name'] == old ? <String, dynamic>{...s, 'name': name} : s,
          )
          .toList();
      try {
        if (name == old) {
          await platformChannel.invokeMethod(
            'save',
            settingsJson(
              updatedNames,
              updatedSlots,
              updatedStyles,
              updatedFolders,
            ),
          );
        } else {
          await platformChannel.invokeMethod('rename', {
            'old': old,
            'name': name,
            'settings': settingsJson(
              updatedNames,
              updatedSlots,
              updatedStyles,
              updatedFolders,
            ),
          });
        }
        if (!mounted) return null;
        setState(() {
          subjectNames = updatedNames;
          slots = updatedSlots;
          coverStyles = updatedStyles;
          folders = updatedFolders;
          if (currentView == old) currentView = name;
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
          showMessage(
            'No se pudo editar la materia. Inténtalo de nuevo.',
            kind: NoticeKind.error,
          );
        }
        return null;
      }
    }
    return name;
  }

  /// Class times shown at the top of a subject.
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
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(Icons.calendar_month_rounded, color: accentColor),
          title: Text(
            'Clases semanales',
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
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
                        color: backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          title: Text(
                            weekdayNames[slot['day'] - 1],
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${formatTime(slot['start'])} – ${formatTime(slot['end'])}',
                          ),
                          onTap: () => editClass(slot),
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

  /// Cover of a subject, with its photo count and class days.
  Widget subjectCard(String name, List<Map> photos) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Abrir ${subjectLabel(name)}',
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              touchFeedback();
              openView(name);
            },
            child: NotebookCover(
              name,
              colorIndex: subjectNames.indexOf(name),
              style: coverStyles[name],
              photo: photos.isEmpty ? null : photoImage(photos.first),
            ),
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: () => openView(name),
          child: Text(
            subjectLabel(name),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: textColor,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => openView(name),
                child: Padding(
                  padding: const EdgeInsets.only(top: 3, bottom: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        countLabel(photos.length, 'foto', 'fotos'),
                        style: TextStyle(color: secondaryColor, fontSize: 12),
                      ),
                      const SizedBox(height: 7),
                      if (name.isEmpty)
                        Text(
                          'Por organizar',
                          style: TextStyle(
                            color: secondaryColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else if (scheduledDays(name).isNotEmpty)
                        WeekdayDots(
                          scheduledDays(name),
                          subjectColors(name)[1],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (name.isNotEmpty)
              IconButton(
                tooltip: 'Editar ${subjectLabel(name)}',
                onPressed: () => editSubject(name),
                icon: Icon(
                  Icons.edit_outlined,
                  color: secondaryColor,
                  size: 18,
                ),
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
              colorIndex: subjectNames.indexOf(name),
              style: coverStyles[name],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TitleText(subjectLabel(name), 23),
                const SizedBox(height: 9),
                Text(
                  countLabel(classes, 'clase semanal', 'clases semanales'),
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  countLabel(count, 'foto', 'fotos'),
                  style: TextStyle(color: secondaryColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
