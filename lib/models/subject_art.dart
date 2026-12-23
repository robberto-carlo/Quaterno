enum SubjectArt {
  physics,
  calculus,
  algebra,
  code,
  language,
  reading,
  general,
  chemistry,
  biology,
  geometry,
  history,
  art,
  music,
  sports,
  geography,
  astronomy,
  statistics,
  economics,
  law,
  health,
  engineering,
  robotics,
  ecology,
  photography,
}

SubjectArt subjectArt(String name) {
  final text = name.toLowerCase();
  if (text.contains('deport') ||
      text.contains('educación física') ||
      text.contains('educacion fisica') ||
      text.contains('fútbol') ||
      text.contains('futbol')) {
    return SubjectArt.sports;
  }
  if (text.contains('geogra')) return SubjectArt.geography;
  if (text.contains('quím') || text.contains('quim')) {
    return SubjectArt.chemistry;
  }
  if (text.contains('estad')) return SubjectArt.statistics;
  if (text.contains('fís') ||
      text.contains('fis') ||
      text.contains('ciencia')) {
    return SubjectArt.physics;
  }
  if (text.contains('cálc') || text.contains('calc') || text.contains('mate')) {
    return SubjectArt.calculus;
  }
  if (text.contains('álg') || text.contains('alg')) {
    return SubjectArt.algebra;
  }
  if (text.contains('progra') ||
      text.contains('software') ||
      text.contains('compu')) {
    return SubjectArt.code;
  }
  if (text.contains('inglés') ||
      text.contains('ingles') ||
      text.contains('idioma')) {
    return SubjectArt.language;
  }
  if (text.contains('historia')) return SubjectArt.history;
  if (text.contains('español') || text.contains('liter')) {
    return SubjectArt.reading;
  }
  const others = {
    'biolog': SubjectArt.biology,
    'geometr': SubjectArt.geometry,
    'músic': SubjectArt.music,
    'music': SubjectArt.music,
    'astron': SubjectArt.astronomy,
    'econom': SubjectArt.economics,
    'finanz': SubjectArt.economics,
    'contab': SubjectArt.economics,
    'derecho': SubjectArt.law,
    'salud': SubjectArt.health,
    'medicina': SubjectArt.health,
    'anatom': SubjectArt.health,
    'robót': SubjectArt.robotics,
    'robot': SubjectArt.robotics,
    'ingenier': SubjectArt.engineering,
    'mecán': SubjectArt.engineering,
    'mecan': SubjectArt.engineering,
    'ecolog': SubjectArt.ecology,
    'ambient': SubjectArt.ecology,
    'fotogr': SubjectArt.photography,
  };
  for (final entry in others.entries) {
    if (text.contains(entry.key)) return entry.value;
  }
  return SubjectArt.general;
}
