import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/row_builder.dart';
import 'package:shop/scan/table_layout.dart';

const _synonyms = {
  'qty': [['Qty'], ['Quantity'], ['Oty'], ['Pcs'], ['Nos']],
  'rate': [['Rate'], ['Price'], ['Unit', 'Price']],
  'gross': [['Gross'], ['Gross', 'Value']],
  'total': [['Total'], ['Amount'], ['Net', 'Amount']],
  'mrp': [['MRP'], ['Mrp']],
  'gst': [['GST', '%'], ['Gst']],
  'disc': [['Disc'], ['Discount']],
};

/// A made-up bill with random columns, header wording and layout.
({List<OcrWord> words, List<String> roles, int n}) gen(int seed) {
  final rnd = Random(seed);
  final extras = ['mrp', 'gross', 'gst', 'disc']..shuffle(rnd);
  final roles = ['qty', 'rate', 'total', ...extras.take(rnd.nextInt(4))]
    ..shuffle(rnd);
  final n = 5 + seed % 6;
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
  double right(int c) => 700.0 + c * 300;

  add('SHOP', 100, 40, 120);
  add('NAME', 240, 40, 120);
  add('Phone', 100, 100, 100);
  add('9876543210', 220, 100, 200);
  add('Date', 500, 100, 80);
  add('12/11/2026', 600, 100, 200);

  for (var c = 0; c < roles.length; c++) {
    final opts = _synonyms[roles[c]]!;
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
    for (var c = 0; c < roles.length; c++) {
      if (rnd.nextInt(12) == 0) continue;
      final text =
          '${rnd.nextInt(900) + 10}.${(rnd.nextInt(100)).toString().padLeft(2, '0')}';
      final wd = 60.0 + rnd.nextInt(70);
      add(text, right(c) + (rnd.nextDouble() - 0.5) * 6 - wd, y, wd);
    }
  }

  final fy = 240.0 + n * 70 + 40;
  add('Total', 100, fy, 100);
  add('123.45', right(0) - 90, fy, 90);
  add('678.90', right(1) - 90, fy, 90);
  add('Rupees', 100, fy + 70, 100);
  add('Only', 220, fy + 70, 80);
  return (words: words, roles: roles, n: n);
}

List<OcrRow> rowsFrom(String name) {
  final words = parseDumpWords(File('test/fixtures/$name.txt').readAsStringSync());
  return buildRows(words).rows;
}

void main() {
  test('role words', () {
    expect(roleOfLabel('Unit Price'), 'rate');
    expect(roleOfLabel('Gross Value'), 'gross');
    expect(roleOfLabel('Oty'), 'qty');
    expect(roleOfLabel('Net Amount'), 'total');
    expect(roleOfLabel('Dis |Amount'), 'disc');
    expect(roleOfLabel('Date'), null);
  });

  test('200 random bills: region, columns and roles are found', () {
    for (var seed = 0; seed < 200; seed++) {
      final g = gen(seed);
      final rows = buildRows(g.words).rows;
      final t = detectTable(rows);
      expect(t, isNotNull, reason: 'seed $seed: no table');
      final startIdx = rows.indexWhere((r) => r.text.startsWith('Item 0'));
      expect(t!.start, startIdx, reason: 'seed $seed: start');
      expect(t.end - t.start, g.n, reason: 'seed $seed: row count');
      expect(t.columns.length, g.roles.length, reason: 'seed $seed: columns');
      expect(t.columns.map((c) => c.role).toList(), g.roles,
          reason: 'seed $seed: roles');
    }
  });

  test('bill 1 (real): item rows found', () {
    final rows = rowsFrom('bill1_full');
    final t = detectTable(rows)!;
    expect(rows[t.start].text, contains('Chandrika'));
    expect(t.end - t.start, 5);
    expect(t.headerFrom, greaterThanOrEqualTo(0));
  });

  test('bill 2 (real): item rows found', () {
    final rows = rowsFrom('bill2_full');
    final t = detectTable(rows)!;
    expect(rows[t.start].text, contains('INDEX'));
    expect(t.end - t.start, 3);
    expect(t.headerFrom, greaterThanOrEqualTo(0));
  });
}
