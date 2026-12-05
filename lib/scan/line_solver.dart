import 'dart:math' as math;

import 'ocr_dump.dart';

const gstRates = [0, 5, 12, 18, 28];

/// One bill line read from a row. Money is in paise.
class SolvedLine {
  const SolvedLine({
    required this.name,
    required this.qty,
    required this.ratePaise,
    required this.grossPaise,
    required this.totalPaise,
    required this.gstPercent,
    required this.glued,
    required this.ambiguous,
    this.mrpPaise,
  });
  final String name;
  final int qty;
  final int ratePaise, grossPaise, totalPaise;
  final int gstPercent;

  /// Qty and rate were stuck together in one printed number.
  final bool glued;

  /// Two different readings fit equally well. Needs a look.
  final bool ambiguous;

  /// Printed MRP per piece, or null when not found.
  final int? mrpPaise;
}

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
  final p = [...parts]..removeWhere((w) => RegExp(r'^\d{6,}[A-Za-z]?\|?$').hasMatch(w));
  if (p.isNotEmpty) {
    final m = RegExp(r'^\d{1,2}\|?(?=[A-Za-z])').firstMatch(p.first);
    if (m != null) p[0] = p.first.substring(m.end);
  }
  while (p.isNotEmpty && (p.last == 'MRP' || p.last.isEmpty)) {
    p.removeLast();
  }
  return p.join(' ').trim();
}

int _paise(double v) => (v * 100).round();

class _Tok {
  _Tok(this.v, this.x, this.src);
  final double v, x;
  final int src;
}

class _Sol {
  _Sol(this.q, this.r, this.gross, this.total, this.pct, this.glued,
      this.penalty, this.totalX, this.qx);
  final double q, r, gross, total, totalX, qx;
  final int pct, penalty;
  final bool glued;
}

/// Reads one grouped row. Returns null when no reading passes the maths.
SolvedLine? solveRow(OcrRow row) {
  // Join "32," + "86" into 32.86.
  final items = <(String, double)>[];
  final ws = row.words;
  for (var i = 0; i < ws.length; i++) {
    final w = ws[i];
    if (w.text.endsWith(',') &&
        isNumericToken(w.text) &&
        i + 1 < ws.length &&
        RegExp(r'^\d{2}$').hasMatch(ws[i + 1].text)) {
      final head = w.text.substring(0, w.text.length - 1);
      items.add(('$head.${ws[i + 1].text}', w.cx));
      i++;
    } else {
      items.add((w.text, w.cx));
    }
  }

  // Numbers before the first name word are serial no. / HSN, not quantities.
  final firstName = items.indexWhere((e) => !isNumericToken(e.$1));
  final skip = firstName < 0 ? 0 : firstName;

  final nameParts = <String>[];
  final toks = <_Tok>[];
  final glue = <(double, double, double, int)>[]; // qty, rate, x, src
  for (var i = 0; i < items.length; i++) {
    final (t, x) = items[i];
    if (!isNumericToken(t)) {
      nameParts.add(t);
      continue;
    }
    if (i < skip) continue;
    for (final v in numbersIn(t)) {
      toks.add(_Tok(v, x, i));
    }
    final g = RegExp(r'^(\d{2,})\.(\d{2})$').firstMatch(_clean(t));
    if (g != null) {
      final ip = g[1]!;
      for (var k = 1; k < ip.length; k++) {
        glue.add((
          double.parse(ip.substring(0, k)),
          double.parse('${ip.substring(k)}.${g[2]}'),
          x,
          i,
        ));
      }
    }
  }

  final sols = <_Sol>[];
  void tryPair(double q, double r, double qx, double rx, int qs, int rs,
      bool glued) {
    if (q <= 0 || q > 99999 || q != q.roundToDouble() || r <= 0) return;
    for (final g in toks) {
      if (g.src == qs || g.src == rs) continue;
      if ((q * r - g.v).abs() > math.max(0.05, 0.002 * g.v)) continue;
      _Tok? bt;
      var bp = 0;
      for (final t in toks) {
        if (t.src == qs || t.src == rs || t.src == g.src) continue;
        for (final p in gstRates) {
          if ((g.v * (1 + p / 100) - t.v).abs() <= 0.03 &&
              (bt == null || t.x > bt.x)) {
            bt = t;
            bp = p;
          }
        }
      }
      if (bt == null) continue;
      // Columns read Qty, Rate, Gross, Total from left to right.
      final pen = (qx <= rx ? 0 : 1) + (rx < g.x ? 0 : 1) + (g.x < bt.x ? 0 : 1);
      sols.add(_Sol(q, r, g.v, bt.v, bp, glued, pen, bt.x, qx));
    }
  }

  for (final q in toks) {
    for (final r in toks) {
      if (q.src == r.src) continue;
      tryPair(q.v, r.v, q.x, r.x, q.src, r.src, false);
    }
  }
  for (final (q, r, x, s) in glue) {
    tryPair(q, r, x, x, s, s, true);
  }
  if (sols.isEmpty) return null;

  sols.sort((a, b) {
    var c = (a.glued ? 1 : 0).compareTo(b.glued ? 1 : 0);
    if (c != 0) return c;
    c = a.penalty.compareTo(b.penalty);
    if (c != 0) return c;
    return b.totalX.compareTo(a.totalX);
  });
  final best = sols.first;
  final ambiguous = sols.skip(1).any((s) =>
      s.glued == best.glued &&
      s.penalty == best.penalty &&
      (s.q != best.q || _paise(s.r) != _paise(best.r)));
  // MRP: nearest number left of the quantity that is at least the rate.
  _Tok? mt;
  for (final t in toks) {
    if (t.x < best.qx && t.v >= best.r && (mt == null || t.x > mt.x)) mt = t;
  }
  return SolvedLine(
    name: cleanName(nameParts),
    qty: best.q.round(),
    ratePaise: _paise(best.r),
    grossPaise: _paise(best.gross),
    totalPaise: _paise(best.total),
    gstPercent: best.pct,
    glued: best.glued,
    ambiguous: ambiguous,
    mrpPaise: mt == null ? null : _paise(mt.v),
  );
}

/// True when the line totals add up to the printed total, within Rs 1.
bool sumMatches(Iterable<SolvedLine> lines, int printedPaise) {
  final sum = lines.fold<int>(0, (a, l) => a + l.totalPaise);
  return (sum - printedPaise).abs() <= 100;
}
