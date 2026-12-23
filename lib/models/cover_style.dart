import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quaterno/models/subject_art.dart';

const coverColors = [
  [Color(0xffe4e8ff), Color(0xff4c59c1)],
  [Color(0xffdcf2e8), Color(0xff257b60)],
  [Color(0xffffebcf), Color(0xff9a5a20)],
  [Color(0xfff1e3fa), Color(0xff8551a4)],
  [Color(0xfff9dfe3), Color(0xffa23855)],
  [Color(0xffd9edf5), Color(0xff236c91)],
  [Color(0xfff3edca), Color(0xff88721b)],
  [Color(0xffe1e6eb), Color(0xff4c5869)],
  // Saved covers store an index: only ever append here.
  [Color(0xffffe0d3), Color(0xffb0452a)],
  [Color(0xfffff0b8), Color(0xff8a6100)],
  [Color(0xffe8f3cc), Color(0xff54741a)],
  [Color(0xffd3f1f0), Color(0xff147575)],
  [Color(0xffdbe7ff), Color(0xff2459b8)],
  [Color(0xfff3dcee), Color(0xff8a2f76)],
  [Color(0xffeee0d4), Color(0xff74492c)],
  [Color(0xffdbe9dc), Color(0xff2f5d3a)],
];

/// Fill, text, edge and spine of a class: the same soft tint in both themes,
/// slightly dimmed on dark so it does not glare.
(Color, Color, Color, Color) classBlockColors(List<Color> colors, bool dark) {
  final fill = Color.lerp(colors[0], colors[1], .14)!;
  return (
    dark ? Color.lerp(fill, Colors.black, .12)! : fill,
    Color.lerp(colors[1], Colors.black, dark ? .56 : .48)!,
    colors[1].withValues(alpha: .6),
    colors[1],
  );
}

List<Color> coverColorsFor(String name, {int? index, CoverStyle? style}) =>
    name.isEmpty
    ? const [Color(0xffe9ebf0), Color(0xff535e74)]
    : coverColors[style?.colorIndex ??
          ((index ?? name.codeUnits.fold<int>(0, (a, b) => a + b)) % 4)];

/// A cover is independent of the subject's name, its schedule and its photos.
class CoverStyle {
  final int? colorIndex;
  final SubjectArt? art;
  final Uint8List? photo;
  const CoverStyle({this.colorIndex, this.art, this.photo});
  Map<String, dynamic> toJson() => {
    if (colorIndex != null) 'color': colorIndex,
    if (art != null) 'art': art!.name,
    if (photo != null) 'photo': base64Encode(photo!),
  };
  factory CoverStyle.fromJson(Map value) {
    final color = value['color'];
    final art = SubjectArt.values
        .where((a) => a.name == value['art'])
        .firstOrNull;
    Uint8List? photo;
    final encoded = value['photo'];
    if (encoded is String && encoded.length <= 500000) {
      try {
        final bytes = base64Decode(encoded);
        if (bytes.isNotEmpty) photo = bytes;
      } catch (_) {}
    }
    return CoverStyle(
      colorIndex: color is int && color >= 0 && color < coverColors.length
          ? color
          : null,
      art: art,
      photo: photo,
    );
  }
}
