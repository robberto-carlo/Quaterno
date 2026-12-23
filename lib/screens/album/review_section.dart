part of 'album_screen.dart';

/// Reviewing the photos waiting for a decision.
mixin _Review on _Photos {
  Future<void> savePicked(String? tag) async {
    if (savingPicked) return;
    final photos = items
        .where((p) => p['state'] == 1 && pickedPhotoIds.contains(p['id']))
        .toList();
    if (photos.isEmpty) return;
    setState(() => savingPicked = true);
    await persistPhotoTags(photos, tag);
    if (mounted) setState(() => savingPicked = false);
  }

  /// Shortcuts that choose every pending photo or those of one subject.
  Widget pickChips(List<Map> review) {
    final bySubject = <String, List<Map>>{};
    for (final p in review) {
      bySubject.putIfAbsent(photoSubject(p), () => []).add(p);
    }
    Widget chip(String text, List<Map> photos, [Color? color]) {
      final active = pickedPhotoIds.containsAll([
        for (final p in photos) p['id'],
      ]);
      return FilterChip(
        selected: active,
        showCheckmark: false,
        avatar: Icon(
          active ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 18,
          color: active ? accentColor : color ?? secondaryColor,
        ),
        label: Text('$text · ${photos.length}'),
        labelStyle: TextStyle(color: textColor, fontWeight: FontWeight.w700),
        backgroundColor: palette.surface,
        selectedColor: palette.tint,
        side: BorderSide(color: active ? accentColor : borderColor),
        onSelected: (_) => togglePicked(photos),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BodyText('Deja presionada una foto para elegir varias.'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              chip('Todas', review),
              if (bySubject.length > 1)
                for (final entry in bySubject.entries)
                  chip(
                    subjectLabel(entry.key),
                    entry.value,
                    subjectColors(entry.key)[1],
                  ),
            ],
          ),
        ),
      ],
    );
  }

  /// Actions for the chosen photos.
  Widget pickedBar() => Material(
    color: palette.surface,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                'No son apuntes',
                savingPicked ? null : () => savePicked(hiddenTag),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                'Guardar ${pickedPhotoIds.length}',
                savingPicked ? null : () => savePicked(null),
                primary: true,
                icon: Icons.check_rounded,
              ),
            ),
          ],
        ),
      ),
    ),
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
            openView(reviewView);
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
                          Text(
                            '$count',
                            style: const TextStyle(
                              fontFamily: 'SpaceGrotesk',
                              fontSize: 46,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            count == 1
                                ? 'foto por revisar'
                                : 'fotos por revisar',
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
                                    child: photoImage(photos[i]),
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
}
