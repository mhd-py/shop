import 'ocr_dump.dart';
import 'table_layout.dart';
import 'text_utils.dart';

const _gstRates = [0, 5, 12, 18, 28];

class ColumnRoles {
  const ColumnRoles(this.byRole, this.fitRows, this.evaluated, this.confident,
      {this.threeColumn = false});

  /// Role name to column index. Always has qty, rate, gross, total.
  /// May also have mrp. In three-column mode gross is the total column.
  final Map<String, int> byRole;

  /// Rows where the maths fits, out of [evaluated] rows with all values.
  final int fitRows, evaluated;
  final bool confident;

  /// The bill has only qty, rate and amount (amount = qty x rate).
  final bool threeColumn;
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

class _Found {
  _Found(this.pick, this.fit, this.eval, this.score);
  final List<int> pick;
  final int fit, eval, score;
  bool get confident => eval > 0 && fit >= 1 && fit >= 0.6 * eval;
}

/// Tries every ordered choice of distinct columns for [names] and keeps the
/// one whose maths fits the most rows (header and order break ties).
_Found _search(List<List<double?>> m, TableLayout t, List<String> names) {
  final k = t.columns.length;
  final n = names.length;
  var best = -1;
  var bestPick = <int>[];
  var bf = 0, be = 0;
  final pick = List<int>.filled(n, -1);
  final used = <int>{};

  void go(int d) {
    if (d == n) {
      var fit = 0, ev = 0;
      for (final row in m) {
        final v = [for (final c in pick) row[c]];
        if (v.any((e) => e == null)) continue;
        ev++;
        final ok = n == 4
            ? fitsMaths(v[0]!, v[1]!, v[2]!, v[3]!)
            : grossFits(v[0]!, v[1]!, v[2]!);
        if (ok) fit++;
      }
      var score = fit * 10;
      for (var i = 0; i < n; i++) {
        if (t.columns[pick[i]].role == names[i]) score += 4;
      }
      for (var i = 0; i < n - 1; i++) {
        if (pick[i] < pick[i + 1]) score += 1;
      }
      if (score > best) {
        best = score;
        bestPick = [...pick];
        bf = fit;
        be = ev;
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
  return _Found(bestPick, bf, be, best);
}

/// Step 3 of the table reader: which column holds qty, rate, gross, total.
/// Bills with only qty, rate and amount are read as three columns.
/// Returns null when there are fewer than 3 columns.
ColumnRoles? assignRoles(List<OcrRow> rows, TableLayout t) {
  final k = t.columns.length;
  if (k < 3) return null;
  final m = cellMatrix(rows, t);

  final f4 = k >= 4 ? _search(m, t, ['qty', 'rate', 'gross', 'total']) : null;
  final f3 = _search(m, t, ['qty', 'rate', 'total']);

  _Found chosen;
  var three = false;
  if (f4 != null && f4.confident) {
    chosen = f4;
  } else if (k == 3 ? f3.confident : f3.eval >= 2 && f3.fit >= 0.8 * f3.eval) {
    chosen = f3;
    three = true;
  } else {
    chosen = f4 ?? f3;
    three = f4 == null;
  }

  final b = chosen.pick;
  final byRole = three
      ? {'qty': b[0], 'rate': b[1], 'total': b[2], 'gross': b[2]}
      : {'qty': b[0], 'rate': b[1], 'gross': b[2], 'total': b[3]};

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

  return ColumnRoles(byRole, chosen.fit, chosen.eval, chosen.confident,
      threeColumn: three);
}

/// Roles from the shopkeeper's choice: one entry per detected column, each
/// 'qty', 'rate', 'gross', 'total', 'mrp' or 'ignore'. Needs qty, rate and
/// total once each. Without 'gross' the bill is read as three columns.
/// Returns null for an unusable choice.
ColumnRoles? rolesFromChoice(
    List<OcrRow> rows, TableLayout t, List<String> choice) {
  if (choice.length != t.columns.length) return null;
  const known = {'qty', 'rate', 'gross', 'total', 'mrp'};
  final idx = <String, int>{};
  for (var i = 0; i < choice.length; i++) {
    final r = choice[i];
    if (r == 'ignore') continue;
    if (!known.contains(r) || idx.containsKey(r)) return null;
    idx[r] = i;
  }
  if (!idx.containsKey('qty') ||
      !idx.containsKey('rate') ||
      !idx.containsKey('total')) {
    return null;
  }
  final three = !idx.containsKey('gross');
  final byRole = <String, int>{...idx};
  if (three) byRole['gross'] = idx['total']!;

  var fit = 0, ev = 0;
  for (final row in cellMatrix(rows, t)) {
    final q = row[idx['qty']!], r = row[idx['rate']!], tt = row[idx['total']!];
    final g = three ? tt : row[idx['gross']!];
    if (q == null || r == null || g == null || tt == null) continue;
    ev++;
    if (three ? grossFits(q, r, tt) : fitsMaths(q, r, g, tt)) fit++;
  }
  return ColumnRoles(byRole, fit, ev, true, threeColumn: three);
}
