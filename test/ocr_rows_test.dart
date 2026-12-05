import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';

List<OcrRow> rowsOf(String path) {
  final words = parseDumpWords(File(path).readAsStringSync());
  return groupRows(words, estimateSlope(words));
}

OcrRow rowWith(List<OcrRow> rows, String word) =>
    rows.firstWhere((r) => r.words.any((w) => w.text.contains(word)));

void main() {
  test('bill 1: tilted columns land on the right row', () {
    final rows = rowsOf('test/fixtures/bill1.txt');
    final texts = {
      'Chandrika': ['385.68', '404.96)'],
      'LIME': ['65.72', '69.00'],
      'ROSE': ['65.72', '69,00'],
      'WHITE': ['65.72', '69.00'],
      'Cappuccino': ['81.90', '85.98'],
    };
    texts.forEach((name, nums) {
      final t = rowWith(rows, name).text;
      for (final n in nums) {
        expect(t, contains(n), reason: '$name row: $t');
      }
    });
  });

  test('bill 2: item rows keep their numbers', () {
    final rows = rowsOf('test/fixtures/bill2.txt');
    expect(rowWith(rows, 'INDEX').text, contains('210.01'));
    expect(rowWith(rows, 'SCALE').text, contains('37.50'));
  });
}
