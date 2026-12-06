import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/column_roles.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/row_builder.dart';
import 'package:shop/scan/table_layout.dart';

const _labels = {
  'qty': [['Qty'], ['Quantity'], ['Oty'], ['Pcs']],
  'rate': [['Rate'], ['Price'], ['Unit', 'Price']],
  'gross': [['Gross'], ['Gross', 'Value']],
  'total': [['Total'], ['Amount'], ['Net', 'Amount']],
  'mrp': [['MRP'], ['Mrp']],
  'gst': [['GST', '%'], ['Gst']],
  'disc': [['Disc'], ['Discount']],
};

String _m(double v) => v.toStringAsFixed(2);

/// Random bill with real arithmetic: gross = qty x rate, total = gross + GST.
({List<OcrWord> words, List<String> roles}) gen(int seed) {
  final rnd = Random(seed);
  final extras = ['mrp', 'gst', 'disc']..shuffle(rnd);
  final roles = ['qty', 'rate', 'gross', 'total', ...extras.take(rnd.nextInt(4))]
    ..shuffle(rnd);
  final n = 6 + seed % 6;
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
  double right(int c) => 700.0 + c * 300;

  add('SHOP', 100, 40, 120);
  add('Date', 500, 100, 80);
  add('12/11/2026', 600, 100, 200);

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

  for (var i = 0; i < n; i++) {
    final y = 240 + i * 70 + (rnd.nextDouble() - 0.5) * 8;
    add('Item $i', 100, y, 150);
    final q = rnd.nextInt(40) + 2;
    final rate = (rnd.nextInt(9000) + 100) / 100;
    final gross = (q * rate * 100).round() / 100;
    final pct = [0, 5, 12, 18][rnd.nextInt(4)];
    final total = (gross * (1 + pct / 100) * 100).round() / 100;
    final text = {
      'qty': '$q',
      'rate': _m(rate),
      'gross': _m(gross),
      'total': _m(total),
      'mrp': _m(rate * 1.3),
      'gst': _m(pct.toDouble()),
      'disc': '0.00',
    };
    for (var c = 0; c < roles.length; c++) {
      if (rnd.nextInt(15) == 0) continue;
      final s = text[roles[c]]!;
      final wd = 14.0 * s.length;
      add(s, right(c) + (rnd.nextDouble() - 0.5) * 6 - wd, y, wd);
    }
  }

  final fy = 240.0 + n * 70 + 40;
  add('Total', 100, fy, 100);
  add('123.45', right(0) - 90, fy, 90);
  return (words: words, roles: roles);
}

void main() {
  test('200 random bills: roles found from the maths', () {
    for (var seed = 0; seed < 200; seed++) {
      final g = gen(seed);
      final rows = buildRows(g.words).rows;
      final t = detectTable(rows);
      expect(t, isNotNull, reason: 'seed $seed: no table');
      expect(t!.columns.length, g.roles.length, reason: 'seed $seed: columns');
      final r = assignRoles(rows, t);
      expect(r, isNotNull, reason: 'seed $seed: no roles');
      expect(r!.confident, true,
          reason: 'seed $seed: fit ${r.fitRows}/${r.evaluated}');
      for (final role in ['qty', 'rate', 'gross', 'total']) {
        expect(r.byRole[role], g.roles.indexOf(role),
            reason: 'seed $seed: $role (roles ${g.roles})');
      }
      if (g.roles.contains('mrp')) {
        expect(r.byRole['mrp'], g.roles.indexOf('mrp'),
            reason: 'seed $seed: mrp');
      }
    }
  });

  test('bill 1 (real): roles and first row values', () {
    final words =
        parseDumpWords(File('test/fixtures/bill1_full.txt').readAsStringSync());
    final rows = buildRows(words).rows;
    final t = detectTable(rows)!;
    final r = assignRoles(rows, t)!;
    final info = 'roles ${r.byRole} fit ${r.fitRows}/${r.evaluated} cols '
        '${[for (final c in t.columns) '${c.left.round()}-${c.right.round()} ${c.role}']}';
    expect(r.confident, true, reason: info);
    for (final role in ['qty', 'rate', 'gross', 'total', 'mrp']) {
      expect(r.byRole[role], isNotNull, reason: '$role missing: $info');
    }
    final first = cellMatrix(rows, t)[0];
    expect(first[r.byRole['qty']!], 12, reason: info);
    expect(first[r.byRole['rate']!], 32.14, reason: info);
    expect(first[r.byRole['gross']!], 385.68, reason: info);
    expect(first[r.byRole['total']!], 404.96, reason: info);
    expect(first[r.byRole['mrp']!], 38, reason: info);
  });
}
