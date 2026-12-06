// ignore_for_file: avoid_print
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/row_builder.dart';
import 'package:shop/scan/table_layout.dart';
import 'package:shop/scan/table_reader.dart';

const _labels = {
  'qty': [['Qty'], ['Quantity'], ['Oty'], ['Pcs']],
  'rate': [['Rate'], ['Price'], ['Unit', 'Price']],
  'gross': [['Gross'], ['Gross', 'Value']],
  'total': [['Total'], ['Amount'], ['Net', 'Amount']],
  'mrp': [['MRP'], ['Mrp']],
  'gst': [['GST', '%'], ['Gst']],
  'disc': [['Disc'], ['Discount']],
};
const _core = {'qty', 'rate', 'gross', 'total'};

String _m(double v) => v.toStringAsFixed(2);

class Truth {
  Truth(this.q, this.rate, this.gross, this.total, this.damaged);
  final int q, rate, gross, total;

  /// A core cell was lost, misprinted or glued, so "unverified" is allowed.
  final bool damaged;
}

/// A noisy random bill with real arithmetic.
({List<OcrWord> words, List<Truth> truth, String info}) gen(int seed) {
  final rnd = Random(seed);
  final extras = ['mrp', 'gst', 'disc']..shuffle(rnd);
  final roles = ['qty', 'rate', 'gross', 'total', ...extras.take(rnd.nextInt(4))]
    ..shuffle(rnd);
  final n = 5 + seed % 7;
  final header = rnd.nextInt(100) < 85;
  final serialMode = rnd.nextInt(3); // 0 none, 1 separate, 2 glued to name
  final slope = (rnd.nextDouble() - 0.5) * 0.06;
  final curve = rnd.nextDouble() * 0.000005 * (rnd.nextBool() ? 1 : -1);
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd, {double h = 30}) {
    final y = top + slope * l + curve * (l - 1300) * (l - 1300);
    words.add(OcrWord(t, l, y, l + wd, y + h));
  }

  double right(int c) => 700.0 + c * 300;

  add('SHOP', 100, 40, 120);
  add('Date', 500, 100, 80);
  add('12/11/2026', 600, 100, 200);
  if (header) {
    for (var c = 0; c < roles.length; c++) {
      final opts = _labels[roles[c]]!;
      final label = opts[rnd.nextInt(opts.length)];
      final r = right(c);
      if (label.length == 1) {
        add(label[0], r - 90, 170, 90);
      } else {
        add(label[0], r - 180, 170, 85);
        add(label[1], r - 85, 170, 85);
      }
    }
  }

  final qi = roles.indexOf('qty'), ri = roles.indexOf('rate');
  final truth = <Truth>[];
  for (var i = 0; i < n; i++) {
    final y = 240.0 + i * 70 + (rnd.nextDouble() - 0.5) * 8;
    var damaged = false;
    add(serialMode == 2 ? '${i + 1}Item $i' : 'Item $i', 100, y, 150);
    if (serialMode == 1) add('${i + 1}', 40, y, 40);
    if (rnd.nextInt(100) < 15) add('Large', 100, y + 26, 80);

    final q = rnd.nextInt(40) + 2;
    final rateP = rnd.nextInt(9000) + 100;
    final grossP = q * rateP;
    final pct = [0, 5, 12, 18][rnd.nextInt(4)];
    final totalP = (grossP * (100 + pct) / 100).round();
    final glued = header && qi + 1 == ri && rnd.nextInt(5) == 0;
    if (glued) damaged = true;
    final text = {
      'qty': '$q',
      'rate': _m(rateP / 100),
      'gross': _m(grossP / 100),
      'total': _m(totalP / 100),
      'mrp': _m(rateP * 1.3 / 100),
      'gst': _m(pct.toDouble()),
      'disc': '0.00',
    };
    for (var c = 0; c < roles.length; c++) {
      final role = roles[c];
      if (glued && (role == 'qty' || role == 'rate')) continue;
      if (rnd.nextInt(100) < 5) {
        if (_core.contains(role)) damaged = true;
        continue;
      }
      var s = text[role]!;
      final money = role == 'rate' || role == 'gross' || role == 'total';
      if (_core.contains(role) && s.contains('0') && rnd.nextInt(100) < 3) {
        s = s.replaceFirst('0', 'O');
        damaged = true;
      }
      final r = right(c);
      if (money && rnd.nextInt(100) < 6 && RegExp(r'^\d+\.\d{2}$').hasMatch(s)) {
        final dot = s.indexOf('.');
        final ip = s.substring(0, dot), fp = s.substring(dot + 1);
        const w2 = 28.0;
        final w1 = 14.0 * (ip.length + 1);
        add('$ip,', r - w2 - 6 - w1, y, w1);
        add(fp, r - w2, y, w2);
        continue;
      }
      if (money && rnd.nextInt(100) < 10) s = s.replaceFirst('.', ',');
      if (rnd.nextInt(100) < 6) s = '$s)';
      final wd = 14.0 * s.length;
      add(s, r - wd + (rnd.nextDouble() - 0.5) * 6, y, wd);
    }
    if (glued) {
      add('$q${_m(rateP / 100)}', right(qi) - 90, y, right(ri) - right(qi) + 90);
    }
    truth.add(Truth(q, rateP, grossP, totalP, damaged));
  }

  for (var k = 0; k < 4 + rnd.nextInt(5); k++) {
    add('.', 40 + rnd.nextInt(2400).toDouble(), 240.0 + rnd.nextInt(n * 70), 4,
        h: 5);
  }
  final fy = 240.0 + n * 70 + 40;
  add('Total', 100, fy, 100);
  add('123.45', right(0) - 90, fy, 90);
  add('CGST', 100, fy + 70, 90);
  add('9.00', right(0) - 60, fy + 70, 60);
  add('Rupees', 100, fy + 140, 100);
  return (
    words: words,
    truth: truth,
    info: 'header=$header serial=$serialMode n=$n roles=$roles',
  );
}

/// A table whose numbers do not add up at all.
List<OcrWord> garbage(int seed) {
  final rnd = Random(seed);
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
  const heads = ['Qty', 'Rate', 'Gross', 'Total'];
  for (var c = 0; c < 4; c++) {
    add(heads[c], 700.0 + c * 300 - 90, 170, 90);
  }
  for (var i = 0; i < 7; i++) {
    final y = 240.0 + i * 70;
    add('Item $i', 100, y, 150);
    add('${rnd.nextInt(50) + 1}', 700 - 40, y, 40);
    for (var c = 1; c < 4; c++) {
      final s = _m(rnd.nextDouble() * 5000 + 1);
      add(s, 700.0 + c * 300 - 14.0 * s.length, y, 14.0 * s.length);
    }
  }
  add('Total', 100, 800, 100);
  return words;
}

void main() {
  test('diagnose: every seed whose line count is wrong', () {
    final bad = <String>[];
    var shown = 0;
    for (var seed = 0; seed < 300; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words);
      if (tr == null) {
        final rows = buildRows(g.words).rows;
        final lay = detectTable(rows);
        var what = 'null';
        if (lay != null) {
          final cols = [
            for (final c in lay.columns)
              '${c.left.round()}-${c.right.round()} ${c.role}'
          ];
          what = 'rows ${lay.start}-${lay.end} columns $cols';
        }
        bad.add('seed $seed: NO TABLE  ${g.info}  layout: $what');
        for (var i = 0; i < rows.length; i++) {
          bad.add('    row $i: ${rows[i].text}');
        }
        continue;
      }
      if (tr.lines.length != g.truth.length) {
        bad.add('seed $seed: got ${tr.lines.length} want ${g.truth.length} '
            'table rows ${tr.layout.start}-${tr.layout.end} of '
            '${tr.rows.length}  ${g.info}');
        if (shown++ < 2) {
          for (var i = 0; i < tr.rows.length; i++) {
            bad.add('    row $i: ${tr.rows[i].text}');
          }
        }
      }
      if (!tr.confident) {
        bad.add('seed $seed: NOT CONFIDENT roles=${tr.roles.byRole} '
            'fit ${tr.roles.fitRows}/${tr.roles.evaluated} columns '
            '${[for (final c in tr.layout.columns) '${c.left.round()}-${c.right.round()} ${c.role}']}  ${g.info}');
        if (shown++ < 2) {
          for (var i = 0; i < tr.rows.length; i++) {
            bad.add('    row $i: ${tr.rows[i].text}');
          }
        }
      }
    }
    print('--- ${bad.where((e) => e.startsWith('seed')).length} seeds with a wrong line count');
    bad.forEach(print);
  });

  test('300 noisy bills: verified lines are exact, damage is the only excuse',
      () {
    var lines = 0, unverified = 0;
    for (var seed = 0; seed < 300; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words);
      expect(tr, isNotNull, reason: 'seed $seed: no table read');
      expect(tr!.confident, true,
          reason: 'seed $seed: roles not confident ${tr.roles.byRole} '
              'fit ${tr.roles.fitRows}/${tr.roles.evaluated}');
      expect(tr.lines.length, g.truth.length,
          reason: 'seed $seed: line count');
      for (var i = 0; i < g.truth.length; i++) {
        final l = tr.lines[i], t = g.truth[i];
        final tag = 'seed $seed row $i (damaged ${t.damaged}) '
            'got q=${l.qty} r=${l.ratePaise} g=${l.grossPaise} '
            't=${l.totalPaise} repairs=${l.repairs} name="${l.name}" '
            'want q=${t.q} r=${t.rate} g=${t.gross} t=${t.total}';
        expect(RegExp('^Item $i( |\$)').hasMatch(l.name), true,
            reason: 'name: $tag');
        lines++;
        if (l.verified) {
          expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise],
              [t.q, t.rate, t.gross, t.total],
              reason: 'WRONG BUT VERIFIED: $tag');
        } else {
          unverified++;
          expect(t.damaged, true,
              reason: 'undamaged row left unverified: $tag');
        }
      }
    }
    expect(unverified, lessThan(lines * 0.2), reason: '$unverified of $lines');
  });

  test('numbers that do not add up are never verified', () {
    for (var seed = 0; seed < 100; seed++) {
      final tr = readTable(garbage(seed));
      if (tr == null) continue;
      expect(tr.lines.where((l) => l.verified), isEmpty,
          reason: 'seed $seed: verified a line of random numbers');
    }
  });

  test('random word soup never crashes', () {
    final rnd = Random(7);
    const pool = [
      'Qty', 'Rate', '12.50', '3', '100', 'Total', 'Item', '.', '0.00', '5,',
      '86', 'MRP', 'Rupees', '999999.99', 'x', '(40)', '|', '18.0',
    ];
    for (var s = 0; s < 300; s++) {
      final words = [
        for (var i = 0; i < rnd.nextInt(60); i++)
          () {
            final x = rnd.nextInt(2000).toDouble();
            final y = rnd.nextInt(1500).toDouble();
            return OcrWord(pool[rnd.nextInt(pool.length)], x, y,
                x + 10 + rnd.nextInt(120), y + 8 + rnd.nextInt(30));
          }()
      ];
      expect(() => readTable(words), returnsNormally, reason: 'soup $s');
    }
    expect(readTable(const []), isNull);
  });
}
