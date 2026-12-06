import 'ocr_dump.dart';

class RowsResult {
  const RowsResult(this.rows, this.slope);
  final List<OcrRow> rows;

  /// Page-wide tilt found in pass 1.
  final double slope;
}

double _median(List<double> v) {
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

/// Drops empty words and specks much smaller than the typical word.
List<OcrWord> cleanWords(List<OcrWord> words) {
  final ok = words
      .where((w) => w.text.trim().isNotEmpty && w.height > 0 && w.right > w.left)
      .toList();
  if (ok.length < 5) return ok;
  final med = _median(ok.map((w) => w.height).toList());
  return ok.where((w) => w.height >= med * 0.35).toList();
}

List<OcrRow> _cluster(
    List<OcrWord> words, double Function(OcrWord) yOf, double limit) {
  final items = [for (final w in words) (w: w, y: yOf(w))]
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

/// How far words in each X band sit from their own row's average height,
/// as a smooth function of X.
double Function(double) _residual(
    List<OcrRow> rows, double Function(OcrWord) yOf, int bands) {
  final xs = <double>[];
  final rs = <double>[];
  for (final r in rows) {
    if (r.words.length < 3) continue;
    for (final w in r.words) {
      xs.add(w.cx);
      rs.add(yOf(w) - r.y);
    }
  }
  if (xs.length < 6) return (_) => 0;
  var minX = xs.first, maxX = xs.first;
  for (final x in xs) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
  }
  final width = maxX - minX;
  if (width <= 0) return (_) => 0;
  final per = List.generate(bands, (_) => <double>[]);
  for (var i = 0; i < xs.length; i++) {
    final b = ((xs[i] - minX) / width * bands).floor().clamp(0, bands - 1);
    per[b].add(rs[i]);
  }
  final cx = <double>[];
  final cv = <double>[];
  for (var b = 0; b < bands; b++) {
    if (per[b].length < 3) continue;
    cx.add(minX + (b + 0.5) * width / bands);
    cv.add(_median(per[b]));
  }
  if (cx.length < 2) return (_) => 0;
  return (x) {
    if (x <= cx.first) return cv.first;
    if (x >= cx.last) return cv.last;
    for (var i = 1; i < cx.length; i++) {
      if (x <= cx[i]) {
        final t = (x - cx[i - 1]) / (cx[i] - cx[i - 1]);
        return cv[i - 1] + t * (cv[i] - cv[i - 1]);
      }
    }
    return cv.last;
  };
}

/// Step 1 of the table reader: clean words, remove tilt, then remove the
/// leftover curve, and group into rows.
RowsResult buildRows(List<OcrWord> input, {int bands = 6}) {
  final words = cleanWords(input);
  if (words.isEmpty) return const RowsResult([], 0);
  final slope = estimateSlope(words);
  final limit = _median(words.map((w) => w.height).toList()) * 0.7;
  final fixes = <double Function(double)>[];
  double yOf(OcrWord w) {
    var y = w.cy - slope * w.cx;
    for (final f in fixes) {
      y -= f(w.cx);
    }
    return y;
  }

  var rows = _cluster(words, yOf, limit);
  for (var pass = 0; pass < 2; pass++) {
    fixes.add(_residual(rows, yOf, bands));
    rows = _cluster(words, yOf, limit);
  }
  return RowsResult(rows, slope);
}
