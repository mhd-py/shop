import 'text_utils.dart' show numbersIn;
import 'ocr_dump.dart';
import 'table_layout.dart';

const _required = ['qty', 'rate', 'gross', 'total'];
const _gstRates = [0, 5, 12, 18, 28];

class ColumnRoles {
  const ColumnRoles(this.byRole, this.fitRows, this.evaluated, this.confident);

  /// Role name to column index. Always has qty, rate, gross, total.
  /// May also have mrp.
  final Map<String, int> byRole;

  /// Rows where the maths fits, out of [evaluated] rows with all four values.
  final int fitRows, evaluated;
  final bool confident;
}

class RowCells {
  const RowCells(this.cells, this.loose);

  /// One value per column (null when the cell is empty or not a plain number).
  final List<double?> cells;

  /// Plain numbers lying across two columns (e.g. a glued qty+rate), as text.
  final List<String> loose;
}

String _strip(String t) => t.replaceAll(RegExp(r'^[(|]+|[)|]+$'), '');

/// Reads every data row into its columns.
List<RowCells> readCells(List<OcrRow> rows, TableLayout t) {
  final cols = t.columns;
  final hs = [
    for (var i = t.start; i < t.end; i++) ...rows[i].words.map((w) => w.height)
  ]..sort();
  final tol = hs[hs.length ~/ 2] * 0.5;
  final out = <RowCells>[];
  for (var i = t.start; i < t.end; i++) {
    final line = List<double?>.filled(cols.length, null);
    final loose = <String>[];
    for (final w in rows[i].words) {
      if (!isPlainNumber(w.text)) continue;
      final n = numbersIn(w.text);
      if (n.isEmpty) continue;
      var overlaps = 0;
      for (final c in cols) {
        if (w.right >= c.left && w.left <= c.right) overlaps++;
      }
      if (overlaps >= 2) {
        loose.add(_strip(w.text));
        continue;
      }
      var best = -1;
      var bd = double.infinity;
      for (var c = 0; c < cols.length; c++) {
        if (w.cx < cols[c].left - tol || w.cx > cols[c].right + tol) continue;
        final d = (w.cx - cols[c].cx).abs();
        if (d < bd) {
          bd = d;
          best = c;
        }
      }
      if (best >= 0 && line[best] == null) line[best] = n.first;
    }
    out.add(RowCells(line, loose));
  }
  return out;
}

List<List<double?>> cellMatrix(List<OcrRow> rows, TableLayout t) =>
    [for (final r in readCells(rows, t)) r.cells];

/// qty (a whole number) x rate equals gross, within rounding.
bool grossFits(double q, double r, double g) {
  if (q <= 0 || q > 99999 || q != q.roundToDouble()) return false;
  return (q * r - g).abs() <= (0.002 * g > 0.05 ? 0.002 * g : 0.05);
}

/// The GST rate (0, 5, 12, 18, 28) that turns gross into total, or null.
int? gstOf(double g, double t) {
  for (final p in _gstRates) {
    if ((g * (1 + p / 100) - t).abs() <= 0.03) return p;
  }
  return null;
}

bool fitsMaths(double q, double r, double g, double t) =>
    grossFits(q, r, g) && gstOf(g, t) != null;

/// Step 3 of the table reader: which column holds qty, rate, gross, total.
/// Returns null when there are fewer than 4 columns.
ColumnRoles? assignRoles(List<OcrRow> rows, TableLayout t) {
  final k = t.columns.length;
  if (k < 4) return null;
  final m = cellMatrix(rows, t);

  var bestScore = -1;
  var bestFit = 0, bestEval = 0;
  List<int>? best;
  final pick = List<int>.filled(4, -1);
  final used = <int>{};

  void go(int d) {
    if (d == 4) {
      var fit = 0, ev = 0;
      for (final row in m) {
        final q = row[pick[0]], r = row[pick[1]];
        final g = row[pick[2]], tt = row[pick[3]];
        if (q == null || r == null || g == null || tt == null) continue;
        ev++;
        if (fitsMaths(q, r, g, tt)) fit++;
      }
      var score = fit * 10;
      for (var i = 0; i < 4; i++) {
        if (t.columns[pick[i]].role == _required[i]) score += 4;
      }
      for (var i = 0; i < 3; i++) {
        if (pick[i] < pick[i + 1]) score += 1;
      }
      if (score > bestScore) {
        bestScore = score;
        best = [...pick];
        bestFit = fit;
        bestEval = ev;
      }
      return;
    }
    for (var c = 0; c < k; c++) {
      if (used.contains(c)) continue;
      pick[d] = c;
      used.add(c);
      go(d + 1);
      used.remove(c);
    }
  }

  go(0);
  final b = best!;
  final byRole = {for (var i = 0; i < 4; i++) _required[i]: b[i]};

  // MRP: the header says so, else an unused column whose values are mostly
  // at least the rate (nearest to qty first).
  const notMrp = {'gst', 'disc', 'tax', 'hsn', 'serial'};
  bool mrpLike(int c) {
    var seen = 0, good = 0;
    for (final row in m) {
      final v = row[c], r = row[b[1]];
      if (v == null || r == null) continue;
      seen++;
      if (v >= r - 0.005) good++;
    }
    return seen > 0 && good >= 0.8 * seen;
  }

  int? mrp;
  for (var c = 0; c < k; c++) {
    if (!b.contains(c) && t.columns[c].role == 'mrp') {
      mrp = c;
      break;
    }
  }
  if (mrp == null) {
    final order = [
      for (var c = b[0] - 1; c >= 0; c--) c,
      for (var c = b[0] + 1; c < k; c++) c,
    ];
    for (final c in order) {
      if (b.contains(c) || notMrp.contains(t.columns[c].role)) continue;
      if (mrpLike(c)) {
        mrp = c;
        break;
      }
    }
  }
  if (mrp != null) byRole['mrp'] = mrp;

  final confident =
      bestEval > 0 && bestFit >= 1 && bestFit >= 0.6 * bestEval;
  return ColumnRoles(byRole, bestFit, bestEval, confident);
}
