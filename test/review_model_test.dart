import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/bill_info.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/product_match.dart';
import 'package:shop/scan/review_model.dart';

ReviewResult review(String path, List<MatchCandidate> products) {
  final words = parseDumpWords(File(path).readAsStringSync());
  final rows = groupRows(words, estimateSlope(words));
  return buildReview(rows, products, readBillInfo(rows).totalCandidates);
}

void main() {
  test('bill 1: cost per piece, MRP, green check', () {
    final r = review('test/fixtures/bill1_full.txt', const []);
    expect(r.status, CheckStatus.green);
    expect(r.sumPaise, 69794);
    expect(r.lines.map((l) => l.qty), [12, 2, 2, 2, 1]);
    expect(r.lines.map((l) => l.costPiecePaise), [3375, 3450, 3450, 3450, 8598]);
    expect(r.lines.map((l) => l.mrpPaise), [3800, 4000, 4000, 4000, 10000]);
    expect(r.lines.every((l) => l.ticked && l.productId == null), true);
  });

  test('bill 2: MRP read, exact match chosen, suggestion only otherwise', () {
    final r = review('test/fixtures/bill2_full.txt', const [
      MatchCandidate(7, 'FC Scale 15cm'),
      MatchCandidate(8, 'Balaji Wax Crayons Big'),
    ]);
    expect(r.status, CheckStatus.green);
    expect(r.lines.map((l) => l.mrpPaise), [32400, 500, 1200]);
    expect(r.lines[1].productId, 7);
    expect(r.lines[2].productId, null);
    expect(r.lines[2].suggestions.first.id, 8);
  });

  test('status', () {
    expect(checkStatus(100, []), CheckStatus.orange);
    expect(checkStatus(100, [5000]), CheckStatus.red);
    expect(checkStatus(100, [150]), CheckStatus.green);
  });
}
