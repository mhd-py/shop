import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/bill_checks.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/table_reader.dart';

List<OcrWord> wordsOf(String n) =>
    parseDumpWords(File('test/fixtures/$n.txt').readAsStringSync());

int lineGst(TableRead tr) => tr.lines.fold(
    0, (a, l) => a + (l.totalPaise ?? 0) - (l.grossPaise ?? 0));

void main() {
  test('missingRows', () {
    expect(missingRows(null, 5), 0);
    expect(missingRows(3, 5), 0);
    expect(missingRows(5, 5), 0);
    expect(missingRows(6, 4), 2);
  });

  test('bill 1: serials never exceed the lines, GST matches CGST + SGST', () {
    final tr = readTable(wordsOf('bill1_full'))!;
    final s = maxSerial(tr.rows, tr.layout.start, tr.layout.end);
    expect(s, isNotNull);
    expect(s! <= tr.lines.length, true, reason: 'serial $s');
    expect(lineGst(tr), 3320);
    expect(gstMatches(tr.rows, tr.layout.end, 3320), true);
    expect(gstMatches(tr.rows, tr.layout.end, 5000), false);
    expect(gstMatches(tr.rows, tr.layout.end, 0), null);
  });

  test('bill 2: serials from glued names, GST matches Total GST', () {
    final tr = readTable(wordsOf('bill2_full'))!;
    expect(maxSerial(tr.rows, tr.layout.start, tr.layout.end), 3);
    expect(lineGst(tr), 3776);
    expect(gstMatches(tr.rows, tr.layout.end, 3776), true);
    expect(gstMatches(tr.rows, tr.layout.end, 5000), false);
  });

  test('bill 2 with its first item row removed: a missing line is noticed', () {
    final words = wordsOf('bill2_full')
        .where((w) => !(w.top >= 555 && w.bottom <= 580))
        .toList();
    final tr = readTable(words)!;
    expect(tr.lines.length, 2);
    final s = maxSerial(tr.rows, tr.layout.start, tr.layout.end);
    expect(s, 3);
    expect(missingRows(s, tr.lines.length), 1);
  });
}
