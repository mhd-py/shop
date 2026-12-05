/// One OCR word with its box. Plain Dart, no Flutter, so it is easy to test.
class OcrWord {
  const OcrWord(this.text, this.left, this.top, this.right, this.bottom);
  final String text;
  final double left, top, right, bottom;
  double get cx => (left + right) / 2;
  double get cy => (top + bottom) / 2;
  double get height => bottom - top;
}

class OcrRow {
  OcrRow(this.words, this.y);

  /// Left to right.
  final List<OcrWord> words;

  /// Row position after tilt correction.
  final double y;
  String get text => words.map((w) => w.text).join(' ');
}

/// Reads the "E left,top,right,bottom | text" lines of a scan dump.
List<OcrWord> parseDumpWords(String dump) {
  final re = RegExp(r'^\s+E (\d+),(\d+),(\d+),(\d+) \| (.*)$');
  final out = <OcrWord>[];
  for (final line in dump.split('\n')) {
    final m = re.firstMatch(line.trimRight());
    if (m == null) continue;
    out.add(OcrWord(
      m.group(5)!,
      double.parse(m.group(1)!),
      double.parse(m.group(2)!),
      double.parse(m.group(3)!),
      double.parse(m.group(4)!),
    ));
  }
  return out;
}

/// Finds the tilt (rise per pixel to the right) that makes the words line up
/// into the sharpest horizontal rows. Smallest tilt wins ties.
double estimateSlope(List<OcrWord> words) {
  if (words.length < 4) return 0;
  var best = 0.0;
  var bestScore = -1.0;
  for (var i = 0; i <= 80; i++) {
    for (final s in (i == 0 ? [0.0] : [i / 1000, -i / 1000])) {
      final bins = <int, int>{};
      for (final w in words) {
        final k = ((w.cy - s * w.cx) / 6).floor();
        bins[k] = (bins[k] ?? 0) + 1;
      }
      var score = 0.0;
      for (final c in bins.values) {
        score += c * c;
      }
      if (score > bestScore + 1e-9) {
        bestScore = score;
        best = s;
      }
    }
  }
  return best;
}

/// Groups words into rows after removing the tilt. Rows are top to bottom.
List<OcrRow> groupRows(List<OcrWord> words, double slope) {
  if (words.isEmpty) return [];
  final hs = words.map((w) => w.height).toList()..sort();
  final limit = hs[hs.length ~/ 2] * 0.7;
  final items = [for (final w in words) (w: w, y: w.cy - slope * w.cx)]
    ..sort((a, b) => a.y.compareTo(b.y));

  final rows = <OcrRow>[];
  var cur = <OcrWord>[];
  var sum = 0.0;
  void flush() {
    if (cur.isEmpty) return;
    cur.sort((a, b) => a.left.compareTo(b.left));
    rows.add(OcrRow(cur, sum / cur.length));
    cur = <OcrWord>[];
    sum = 0;
  }

  for (final it in items) {
    if (cur.isNotEmpty && it.y - sum / cur.length > limit) flush();
    cur.add(it.w);
    sum += it.y;
  }
  flush();
  return rows;
}
