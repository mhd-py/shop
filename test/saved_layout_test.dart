import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/review_model.dart';

List<OcrWord> wordsOf(String n) =>
    parseDumpWords(File('test/fixtures/$n.txt').readAsStringSync());

List<int> qtys(ReviewResult r) => [for (final l in r.lines) l.qty];
List<int> costs(ReviewResult r) => [for (final l in r.lines) l.costPiecePaise];

void main() {
  final words = wordsOf('bill1_full');
  final auto = buildReview(words, const []);
  final choice = [for (final c in auto.columns) c.role];

  test('a saved layout that fits is used', () {
    final r = buildReview(words, const [], savedLayout: choice);
    expect(r.usedSavedLayout, true);
    expect(qtys(r), qtys(auto));
    expect(costs(r), costs(auto));
    expect(r.notes.join(' '), isNot(contains('did not fit')));
  });

  test('a saved layout with another column count is ignored', () {
    final r = buildReview(words, const [], savedLayout: [...choice, 'ignore']);
    expect(r.usedSavedLayout, false);
    expect(qtys(r), qtys(auto));
    expect(r.notes.join(' '), contains('did not fit'));
  });

  test('a saved layout whose maths does not fit is rejected', () {
    final swapped = [...choice];
    final q = swapped.indexOf('qty'), p = swapped.indexOf('rate');
    expect(q >= 0 && p >= 0, true);
    swapped[q] = 'rate';
    swapped[p] = 'qty';
    final r = buildReview(words, const [], savedLayout: swapped);
    expect(r.usedSavedLayout, false);
    expect(qtys(r), qtys(auto));
    expect(costs(r), costs(auto));
    expect(r.notes.join(' '), contains('did not fit'));
  });

  test('a layout the shopkeeper chose now beats a saved one', () {
    final r = buildReview(words, const [],
        columnChoice: choice, savedLayout: [...choice, 'ignore']);
    expect(r.usedSavedLayout, false);
    expect(r.notes.join(' '), isNot(contains('did not fit')));
  });

  test('the supplier is read from the bill', () {
    final b2 = buildReview(wordsOf('bill2_full'), const []);
    expect(b2.supplierGstin, '32AARFT4615P1ZL');
    expect(b2.supplierName, 'TRENDS TODAY BOOKS (KALPETTA) LLP');
    expect(auto.supplierGstin, null);
  });
}
