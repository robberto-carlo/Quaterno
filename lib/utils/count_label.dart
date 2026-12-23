/// "1 foto", "3 fotos".
String countLabel(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';
