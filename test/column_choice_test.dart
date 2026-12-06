import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/review_model.dart';
import 'package:shop/scan/table_reader.dart';

String _m(double v) => v.toStringAsFixed(2);

/// Clean headerless bill with shuffled columns and real arithmetic.
({List<OcrWord> words, List<String> roles, List<List<int>> truth}) gen(
    int seed) {
  final rnd = Random(seed);
  final roles = ['qty', 'rate', 'gross', 'total', if (rnd.nextBool()) 'mrp']
    ..shuffle(rnd);
  final n = 5 + seed % 6;
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
  add('SHOP', 100, 40, 120);
  final truth = <List<int>>[];
  for (var i = 0; i < n; i++) {
    final y = 240.0 + i * 70;
    add('Item $i', 100, y, 150);
    final q = rnd.nextInt(40) + 2;
    final rateP = rnd.nextInt(9000) + 100;
    final grossP = q * rateP;
    final pct = [0, 5, 12, 18][rnd.nextInt(4)];
    final totalP = (grossP * (100 + pct) / 100).round();
    final text = {
      'qty': '$q',
      'rate': _m(rateP / 100),
      'gross': _m(grossP / 100),
      'total': _m(totalP / 100),
      'mrp': _m(rateP * 1.3 / 100),
    };
    for (var c = 0; c < roles.length; c++) {
      final s = text[roles[c]]!;
      final wd = 14.0 * s.length;
      add(s, 700.0 + c * 300 - wd, y, wd);
    }
    truth.add([q, rateP, grossP, totalP]);
  }
  add('Total', 100, 240.0 + n * 70 + 40, 100);
  return (words: words, roles: roles, truth: truth);
}

List<List<int?>> _vals(TableRead tr) => [
      for (final l in tr.lines)
        [l.qty, l.ratePaise, l.grossPaise, l.totalPaise, l.verified ? 1 : 0]
    ];

void main() {
  test('200 bills: forcing the true columns reads every line exactly', () {
    for (var seed = 0; seed < 200; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words, columnChoice: g.roles);
      expect(tr, isNotNull, reason: 'seed $seed: no table');
      expect(tr!.lines.length, g.truth.length, reason: 'seed $seed: count');
      for (var i = 0; i < g.truth.length; i++) {
        final l = tr.lines[i];
        expect([l.qty, l.ratePaise, l.grossPaise, l.totalPaise], g.truth[i],
            reason: 'seed $seed row $i roles ${g.roles}');
        expect(l.verified, true, reason: 'seed $seed row $i');
      }
    }
  });

  test('200 bills: forcing the reader\'s own choice changes nothing', () {
    for (var seed = 0; seed < 200; seed++) {
      final g = gen(seed);
      final auto = readTable(g.words)!;
      final forced = readTable(g.words, columnChoice: roleChoice(auto))!;
      expect(_vals(forced), _vals(auto), reason: 'seed $seed');
    }
  });

  test('an unusable choice falls back to the automatic read', () {
    final g = gen(5);
    final auto = _vals(readTable(g.words)!);
    final n = g.roles.length;
    final bad = <List<String>>[
      List.filled(n, 'ignore'),
      [...g.roles]..[0] = g.roles[1],
      [...g.roles, 'qty'],
      List.filled(n, 'qty'),
      [...g.roles]..[0] = 'colour',
    ];
    for (final choice in bad) {
      expect(_vals(readTable(g.words, columnChoice: choice)!), auto,
          reason: '$choice');
    }
  });

  test('review result lists the columns with their roles', () {
    final g = gen(9);
    final r = buildReview(g.words, const [], columnChoice: g.roles);
    expect(r.columns.map((c) => c.role).toList(), g.roles);
    expect(r.columns.every((c) => c.samples.isNotEmpty), true);
    expect(r.lines.every((l) => l.verified && l.ticked), true);
  });
}
