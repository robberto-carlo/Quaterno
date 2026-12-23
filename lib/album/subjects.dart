part of '../album.dart';

/// Subject form, covers and header.
mixin _Subjects on _Folders {
  /// Form to create a subject, or edit [old]. Returns its name.
  Future<String?> createName([String? old]) async {
    String draft = old ?? '';
    CoverStyle? cover = styles[old];
    bool coverChanged = false;
    final result = await sheet<Object>((update) {
      final taken = names
          .where((n) => n != old && n.toLowerCase() == draft.toLowerCase())
          .firstOrNull;
      final valid = draft.isNotEmpty && draft != '!' && taken == null;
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
          tap(
            old == null ? 'Crear materia' : 'Guardar cambios',
            valid && (draft != old || coverChanged)
                ? () => Navigator.pop(context, draft)
                : null,
            primary: true,
          ),
          if (old != null) ...[
            const SizedBox(height: 10),
            tap(
              folders.containsKey(old)
                  ? 'Regresar a mis materias'
                  : 'Guardar en carpeta',
              () => Navigator.pop(context, #folder),
              icon: folders.containsKey(old)
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
            ),
            const SizedBox(height: 10),
            tap(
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
    final updatedStyles = {...styles};
    if (old != null) updatedStyles.remove(old);
    if (cover != null) updatedStyles[name] = cover!;
    final updatedFolders = {
      for (final MapEntry(:key, :value) in folders.entries)
        key == old ? name : key: value,
    };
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
            settingsJson(
              updatedNames,
              updatedSlots,
              updatedStyles,
              updatedFolders,
            ),
          );
        } else {
          await channel.invokeMethod('rename', {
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
          names = updatedNames;
          slots = updatedSlots;
          styles = updatedStyles;
          folders = updatedFolders;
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

  /// Cover of a subject, with its photo count and class days.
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
        const SizedBox(height: 14),
        InkWell(
          onTap: () => open(name),
          child: Text(
            label(name),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => open(name),
                child: Padding(
                  padding: const EdgeInsets.only(top: 3, bottom: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${photos.length} ${photos.length == 1 ? 'foto' : 'fotos'}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 7),
                      if (name.isEmpty)
                        Text(
                          'Por organizar',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else if (scheduledDays(name).isNotEmpty)
                        WeekDays(scheduledDays(name), subjectColors(name)[1]),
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
}
