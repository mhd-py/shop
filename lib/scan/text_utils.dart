String _clean(String t) => t.replaceAll(RegExp(r'^[(|]+|[)|]+$'), '');

/// True for words made only of digits and . , | ( ) such as "404.96)".
bool isNumericToken(String t) => RegExp(r'^\.?\d[\d.,|]*$').hasMatch(_clean(t));

/// All numbers in one printed token, e.g. "65.722.50" gives 65.72 and 2.5.
List<double> numbersIn(String raw) {
  final t = _clean(raw)
      .replaceAllMapped(
          RegExp(r'(\d),(\d{2})(?!\d)'), (m) => '${m[1]}.${m[2]}')
      .replaceAllMapped(RegExp(r'(^|[^\d])\.(\d)'), (m) => '${m[1]}0.${m[2]}');
  return RegExp(r'\d+(?:\.\d{1,2})?')
      .allMatches(t)
      .map((m) => double.parse(m[0]!))
      .toList();
}

/// Removes HSN codes, serial prefixes and a trailing "MRP" from a name.
String cleanName(List<String> parts) {
  final p = [...parts]
    ..removeWhere((w) => RegExp(r'^\d{6,}[A-Za-z]?\|?$').hasMatch(w));
  if (p.isNotEmpty) {
    final m = RegExp(r'^\d{1,2}\|?(?=[A-Za-z])').firstMatch(p.first);
    if (m != null) p[0] = p.first.substring(m.end);
  }
  while (p.isNotEmpty && (p.last == 'MRP' || p.last.isEmpty)) {
    p.removeLast();
  }
  return p.join(' ').trim();
}
