import 'dart:math' as math;

import 'column_roles.dart';
import 'text_utils.dart' show cleanName, isNumericToken;
import 'ocr_dump.dart';
import 'row_builder.dart';
import 'table_layout.dart';

/// One bill line. Money in paise. A null value means it could not be read.
class TableLine {
  const TableLine({
    required this.name,
    required this.rowIndex,
    required this.verified,
    this.qty,
    this.ratePaise,
    this.grossPaise,
    this.totalPaise,
    this.gstPercent,
    this.mrpPaise,
    this.repairs = const [],
    this.ambiguous = false,
  });
  final String name;

  /// Index of the item row in the grouped rows.
  final int rowIndex;
  final int? qty, ratePaise, grossPaise, totalPaise, gstPercent, mrpPaise;

  /// What had to be repaired to read this line (empty means read as printed).
  final List<String> repairs;

  /// Two readings fitted equally well.
  final bool ambiguous;

  /// All four values known, the maths fits, and nothing is ambiguous.
  final bool verified;
}

class TableRead {
  const TableRead(this.rows, this.layout, this.roles, this.lines);
  final List<OcrRow> rows;
  final TableLayout layout;
  final ColumnRoles roles;
  final List<TableLine> lines;
  bool get confident => roles.confident;
}

/// Joins "32," + "86" into 32.86 when OCR split a decimal number.
List<OcrRow> mergeSplitNumbers(List<OcrRow> rows) {
  final out = <OcrRow>[];
  for (final r in rows) {
    final ws = <OcrWord>[];
    for (var i = 0; i < r.words.length; i++) {
      final w = r.words[i];
      if (i + 1 < r.words.length && RegExp(r'^\d+,$').hasMatch(w.text)) {
        final n = r.words[i + 1];
        if (RegExp(r'^\d{2}$').hasMatch(n.text) &&
            n.left - w.right <= w.height) {
          ws.add(OcrWord(
            '${w.text.substring(0, w.text.length - 1)}.${n.text}',
            w.left,
            math.min(w.top, n.top),
            n.right,
            math.max(w.bottom, n.bottom),
          ));
          i++;
          continue;
        }
      }
      ws.add(w);
    }
    out.add(OcrRow(ws, r.y));
  }
  return out;
}

/// HSN codes first, then any plain numbers left at the front of the name.
String _name(List<String> parts) {
  final w = cleanName(parts).split(' ').where((e) => e.isNotEmpty).toList();
  while (w.isNotEmpty && isNumericToken(w.first)) {
    w.removeAt(0);
  }
  return w.join(' ');
}

int _p(double v) => (v * 100).round();

TableLine _resolve(
    String name, int rowIndex, RowCells rc, ColumnRoles roles) {
  final b = roles.byRole;
  double? q = rc.cells[b['qty']!];
  double? r = rc.cells[b['rate']!];
  double? g = rc.cells[b['gross']!];
  final double? t = rc.cells[b['total']!];
  final mrp = b['mrp'] == null ? null : rc.cells[b['mrp']!];
  final repairs = <String>[];
  var ambiguous = false;

  if (q == null && r == null && g != null) {
    // Qty and rate printed as one glued number.
    final sols = <(double, double)>[];
    for (final s in rc.loose) {
      final m = RegExp(r'^(\d{2,})[.,](\d{1,2})$').firstMatch(s);
      if (m == null) continue;
      final ip = m[1]!;
      for (var k = 1; k < ip.length; k++) {
        final qq = double.parse(ip.substring(0, k));
        final rr = double.parse('${ip.substring(k)}.${m[2]}');
        if (rr <= 0) continue;
        final ok = t == null ? grossFits(qq, rr, g) : fitsMaths(qq, rr, g, t);
        if (ok) sols.add((qq, rr));
      }
    }
    if (sols.isNotEmpty) {
      q = sols.first.$1;
      r = sols.first.$2;
      ambiguous = sols.length > 1;
      repairs.add('glued qty+rate');
    }
  } else if (q == null && r != null && g != null) {
    final qq = (g / r).roundToDouble();
    if (grossFits(qq, r, g)) {
      q = qq;
      repairs.add('qty from gross');
    }
  } else if (r == null && q != null && g != null) {
    final rr = (g / q * 100).round() / 100;
    if (rr > 0 && grossFits(q, rr, g)) {
      r = rr;
      repairs.add('rate from gross');
    }
  } else if (g == null && q != null && r != null) {
    g = (q * r * 100).round() / 100;
    repairs.add('gross from qty x rate');
  }

  if (q != null &&
      r != null &&
      g != null &&
      !grossFits(q, r, g) &&
      r == r.roundToDouble() &&
      grossFits(r, q, g)) {
    final x = q;
    q = r;
    r = x;
    repairs.add('qty and rate swapped');
  }

  int? gst;
  var verified = false;
  if (q != null && r != null && g != null && t != null) {
    gst = gstOf(g, t);
    verified = grossFits(q, r, g) && gst != null && !ambiguous;
  }
  return TableLine(
    name: name,
    rowIndex: rowIndex,
    verified: verified,
    qty: q?.round(),
    ratePaise: r == null ? null : _p(r),
    grossPaise: g == null ? null : _p(g),
    totalPaise: t == null ? null : _p(t),
    gstPercent: gst,
    mrpPaise: mrp == null ? null : _p(mrp),
    repairs: repairs,
    ambiguous: ambiguous,
  );
}

/// Steps 1 to 4 together: OCR words in, bill lines out. Null when no table
/// or no column roles could be found.
TableRead? readTable(List<OcrWord> input, {List<String>? columnChoice}) {
  final rows = mergeSplitNumbers(buildRows(input).rows);
  final t = detectTable(rows);
  if (t == null) return null;
  final roles = (columnChoice == null
          ? null
          : rolesFromChoice(rows, t, columnChoice)) ??
      assignRoles(rows, t);
  if (roles == null) return null;
  final cells = readCells(rows, t);

  // A name is every word that is not a plain number, wherever it sits.

  final numeric = <int>[];
  final textOnly = <int>[];
  for (var i = 0; i < cells.length; i++) {
    final has = cells[i].cells.any((e) => e != null) || cells[i].loose.isNotEmpty;
    (has ? numeric : textOnly).add(i);
  }
  if (numeric.isEmpty) return null;

  final parts = <int, List<(int, OcrWord)>>{for (final i in numeric) i: []};
  List<OcrWord> zone(int i) =>
      rows[t.start + i].words.where((w) => !isNumericToken(w.text)).toList();
  for (final i in numeric) {
    for (final w in zone(i)) {
      parts[i]!.add((i, w));
    }
  }
  // A text-only row (a wrapped name) joins the vertically nearest item row.
  for (final i in textOnly) {
    var best = numeric.first;
    var bd = double.infinity;
    for (final j in numeric) {
      final d = (rows[t.start + i].y - rows[t.start + j].y).abs();
      if (d < bd) {
        bd = d;
        best = j;
      }
    }
    for (final w in zone(i)) {
      parts[best]!.add((i, w));
    }
  }

  final lines = <TableLine>[];
  for (final i in numeric) {
    final ps = parts[i]!
      ..sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.left.compareTo(b.$2.left);
      });
    final texts = [for (final p in ps) p.$2.text];
    while (texts.isNotEmpty && isNumericToken(texts.first)) {
      texts.removeAt(0);
    }
    lines.add(_resolve(_name(texts), t.start + i, cells[i], roles));
  }
  return TableRead(rows, t, roles, lines);
}

/// The reader's own column roles as one entry per column, left to right.
List<String> roleChoice(TableRead tr) {
  final out = List<String>.filled(tr.layout.columns.length, 'ignore');
  for (final k in ['total', 'qty', 'rate', 'mrp', 'gross']) {
    final i = tr.roles.byRole[k];
    if (i != null && out[i] == 'ignore') out[i] = k;
  }
  return out;
}
