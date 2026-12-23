import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'design.dart';
import 'subject_art.dart';

class CoverChoice {
  final CoverStyle? style;
  const CoverChoice(this.style);
}

const artNames = <SubjectArt, String>{
  SubjectArt.physics: 'Física',
  SubjectArt.calculus: 'Cálculo',
  SubjectArt.algebra: 'Álgebra',
  SubjectArt.code: 'Código',
  SubjectArt.language: 'Idiomas',
  SubjectArt.reading: 'Lectura',
  SubjectArt.general: 'Apuntes',
  SubjectArt.chemistry: 'Química',
  SubjectArt.biology: 'Biología',
  SubjectArt.geometry: 'Geometría',
  SubjectArt.history: 'Historia',
  SubjectArt.art: 'Arte',
  SubjectArt.music: 'Música',
  SubjectArt.sports: 'Deportes',
  SubjectArt.geography: 'Geografía',
};
const colorNames = [
  'Índigo',
  'Menta',
  'Ámbar',
  'Lavanda',
  'Rosa',
  'Azul',
  'Oliva',
  'Grafito',
];

class CoverPicker extends StatefulWidget {
  final String name;
  final int index;
  final CoverStyle? initial;
  final Future<Uint8List?> Function() pickPhoto;
  const CoverPicker({
    super.key,
    required this.name,
    required this.index,
    required this.initial,
    required this.pickPhoto,
  });
  @override
  State<CoverPicker> createState() => _CoverPickerState();
}

class _CoverPickerState extends State<CoverPicker> {
  late int selectedColor = widget.initial?.colorIndex ?? widget.index % 4;
  late SubjectArt selectedArt = widget.initial?.art ?? subjectArt(widget.name);
  late Uint8List? photo = widget.initial?.photo;
  bool loading = false;
  String? error;
  CoverStyle get style =>
      CoverStyle(colorIndex: selectedColor, art: selectedArt, photo: photo);
  Future<void> choosePhoto() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final selected = await widget.pickPhoto();
      if (mounted && selected != null && selected.isNotEmpty) {
        setState(() => photo = selected);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo abrir esa imagen. Prueba con otra.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MargenPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tu portada',
                style: TextStyle(
                  color: p.text,
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: loading
                  ? null
                  : () => Navigator.pop(context, CoverChoice(style)),
              child: const Text('Listo'),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Center(
          child: SizedBox(
            width: 148,
            child: NotebookCover(widget.name, style: style),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Color',
          style: TextStyle(color: p.text, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (int i = 0; i < covers.length; i++)
              Semantics(
                label: colorNames[i],
                selected: i == selectedColor,
                button: true,
                child: Tooltip(
                  message: colorNames[i],
                  child: InkWell(
                    key: ValueKey('cover-color-$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => selectedColor = i),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: 35,
                          height: 35,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: covers[i][0],
                            border: Border.all(
                              width: i == selectedColor ? 2.5 : 1,
                              color: i == selectedColor ? p.accent : p.border,
                            ),
                          ),
                          child: i == selectedColor
                              ? Icon(
                                  Icons.check_rounded,
                                  color: covers[i][1],
                                  size: 19,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Material(
          color: p.background,
          borderRadius: BorderRadius.circular(13),
          child: ListTile(
            key: const ValueKey('own-cover-photo'),
            leading: Icon(Icons.add_photo_alternate_outlined, color: p.accent),
            title: Text(
              photo == null ? 'Usar una foto propia' : 'Cambiar mi foto',
              style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
            ),
            trailing: loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.chevron_right_rounded, color: p.secondary),
            onTap: loading ? null : choosePhoto,
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              style: TextStyle(color: p.secondary, fontSize: 12),
            ),
          ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Ilustraciones',
                style: TextStyle(color: p.text, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton(
              onPressed: loading
                  ? null
                  : () => Navigator.pop(context, const CoverChoice(null)),
              child: const Text('Automática'),
            ),
          ],
        ),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          crossAxisSpacing: 7,
          mainAxisSpacing: 8,
          childAspectRatio: .94,
          children: [
            for (final a in artNames.keys)
              Semantics(
                button: true,
                selected: photo == null && selectedArt == a,
                label: artNames[a],
                child: InkWell(
                  key: ValueKey('cover-art-${a.name}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() {
                    selectedArt = a;
                    photo = null;
                  }),
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          alignment: Alignment.topRight,
                          children: [
                            NotebookCover(
                              widget.name,
                              style: CoverStyle(
                                colorIndex: selectedColor,
                                art: a,
                              ),
                            ),
                            if (photo == null && selectedArt == a)
                              Container(
                                margin: const EdgeInsets.all(4),
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: p.accent,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        artNames[a]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.secondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: loading
              ? null
              : () => Navigator.pop(context, CoverChoice(style)),
          child: const Text('Usar portada'),
        ),
      ],
    );
  }
}
