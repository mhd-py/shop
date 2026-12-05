import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/line_solver.dart';
import 'package:shop/scan/ocr_dump.dart';

/// Solved lines only. Header, footer and totals rows must not appear.
List<SolvedLine> solve(String path) {
  final words = parseDumpWords(File(path).readAsStringSync());
  return groupRows(words, estimateSlope(words))
      .map(solveRow)
      .whereType<SolvedLine>()
      .toList();
}

void expectLine(SolvedLine l, String name, int qty, int rate, int gross,
    int total, int gst,
    {bool glued = false}) {
  expect(l.name, name);
  expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise, l.gstPercent],
      [qty, rate, gross, total, gst],
      reason: name);
  expect(l.glued, glued, reason: name);
  expect(l.ambiguous, false, reason: name);
}

void main() {
  test('number cleanup', () {
    expect(numbersIn('65.722.50'), [65.72, 2.5]);
    expect(numbersIn('32,86'), [32.86]);
    expect(numbersIn('404.96)'), [404.96]);
    expect(numbersIn('81.90|2.50'), [81.9, 2.5]);
    expect(numbersIn('.00'), [0.0]);
    expect(isNumericToken('Classic(38)'), false);
    expect(isNumericToken('2|FC'), false);
    expect(isNumericToken('404.96)'), true);
  });

  test('name cleanup', () {
    expect(cleanName(['2|FC', 'SCALE', '15CM']), 'FC SCALE 15CM');
    expect(cleanName(['3BALAJI', 'WAX', 'CRAYONS', 'MRP']),
        'BALAJI WAX CRAYONS');
    expect(cleanName(['34011190o', 'GM', 'DYNA', 'WHITE(40)']),
        'GM DYNA WHITE(40)');
  });

  test('bill 1 (full dump): five lines, total 697.94', () {
    final r = solve('test/fixtures/bill1_full.txt');
    expect(r.length, 5);
    expectLine(r[0], 'Chandrika 75g Classic(38)', 12, 3214, 38568, 40496, 5);
    expectLine(r[1], 'GM DYNA LIME(40)', 2, 3286, 6572, 6900, 5);
    expectLine(r[2], 'GM DYNA ROSE(40)', 2, 3286, 6572, 6900, 5);
    expectLine(r[3], 'GM DYNA WHITE(40)', 2, 3286, 6572, 6900, 5);
    expectLine(r[4], 'Kopiko Cappuccino (PKT)100', 1, 8190, 8190, 8598, 5);
    expect(sumMatches(r, 69794), true);
  });

  test('bill 2 (full dump): three lines, total 318.00', () {
    final r = solve('test/fixtures/bill2_full.txt');
    expect(r.length, 3);
    expectLine(r[0], 'INDEX 6S GSM A4 500PCS PKT4802', 1, 17797, 17797, 21001,
        18,
        glued: true);
    expectLine(r[1], 'FC SCALE 15CM', 10, 318, 3178, 3750, 18);
    expectLine(r[2], 'BALAJI WAX CRAYONS', 10, 700, 7000, 7000, 0);
    expect(sumMatches(r, 31800), true);
  });
}
