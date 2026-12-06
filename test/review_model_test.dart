import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/product_match.dart';
import 'package:shop/scan/review_model.dart';

ReviewResult review(String name, List<MatchCandidate> products) => buildReview(
    parseDumpWords(File('test/fixtures/$name.txt').readAsStringSync()),
    products);

void main() {
  test('bill 1: cost per piece, MRP, green check, all ticked', () {
    final r = review('bill1_full', const []);
    expect(r.readFailed, false);
    expect(r.status, CheckStatus.green);
    expect(r.sumPaise, 69794);
    expect(r.lines.map((l) => l.qty), [12, 2, 2, 2, 1]);
    expect(
        r.lines.map((l) => l.costPiecePaise), [3375, 3450, 3450, 3450, 8598]);
    expect(r.lines.map((l) => l.mrpPaise), [3800, 4000, 4000, 4000, 10000]);
    expect(r.lines.every((l) => l.ticked && l.verified && l.productId == null),
        true);
  });

  test('bill 2: glued line repaired but ticked, MRP read, matching', () {
    final r = review('bill2_full', const [
      MatchCandidate(7, 'FC Scale 15cm'),
      MatchCandidate(8, 'Balaji Wax Crayons Big'),
    ]);
    expect(r.status, CheckStatus.green);
    expect(r.printedPaise, 31800);
    expect(r.lines.map((l) => l.mrpPaise), [32400, 500, 1200]);
    expect(r.lines[0].repairs, contains('glued qty+rate'));
    expect(r.lines[0].ticked, true);
    expect(r.lines[1].productId, 7);
    expect(r.lines[2].productId, null);
    expect(r.lines[2].suggestions.first.id, 8);
  });

  test('no table found: nothing invented', () {
    final r = buildReview(const [], const []);
    expect(r.readFailed, true);
    expect(r.lines, isEmpty);
    r.lines.add(ReviewLine(name: '', qty: 1, costPiecePaise: 0));
  });

  test('unclear columns: nothing ticked, bar never green', () {
    final rnd = Random(3);
    final words = <OcrWord>[];
    for (var i = 0; i < 6; i++) {
      final y = 240.0 + i * 70;
      words.add(OcrWord('Item $i', 100, y, 250, y + 30));
      for (var c = 0; c < 4; c++) {
        final s = (rnd.nextDouble() * 5000 + 1).toStringAsFixed(2);
        final x = 700.0 + c * 300;
        words.add(OcrWord(s, x - 14.0 * s.length, y, x, y + 30));
      }
    }
    final r = buildReview(words, const []);
    expect(r.readFailed, false);
    expect(r.columnsUnclear, true);
    expect(r.lines.any((l) => l.ticked), false);
    expect(r.status == CheckStatus.green, false);
    expect(r.notes.join(' '), contains('Columns unclear'));
  });

  test('status', () {
    expect(checkStatus(100, []), CheckStatus.orange);
    expect(checkStatus(100, [5000]), CheckStatus.red);
    expect(checkStatus(100, [150]), CheckStatus.green);
  });
}
