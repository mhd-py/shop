// ignore_for_file: avoid_print
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/ocr_dump.dart';
import 'package:shop/scan/table_reader.dart';

const _labels = {
  'qty': [['Qty'], ['Quantity'], ['Pcs']],
  'rate': [['Rate'], ['Price'], ['Unit', 'Price']],
  'total': [['Amount'], ['Total'], ['Net', 'Amount']],
  'mrp': [['MRP'], ['Mrp']],
};

String _m(double v) => v.toStringAsFixed(2);

class Truth {
  Truth(this.q, this.rate, this.total, this.damaged);
  final int q, rate, total;
  final bool damaged;
}

/// Random bill with only qty, rate and amount (amount = qty x rate).
({List<OcrWord> words, List<Truth> truth, String info}) gen(int seed) {
  final rnd = Random(seed);
  final roles = ['qty', 'rate', 'total', if (rnd.nextInt(3) == 0) 'mrp']
    ..shuffle(rnd);
  final n = 5 + seed % 7;
  final header = rnd.nextInt(100) < 70;
  final words = <OcrWord>[];
  void add(String t, double l, double top, double wd) =>
      words.add(OcrWord(t, l, top, l + wd, top + 30));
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

  final truth = <Truth>[];
  for (var i = 0; i < n; i++) {
    final y = 240.0 + i * 70 + (rnd.nextDouble() - 0.5) * 8;
    add('Item $i', 100, y, 150);
    final q = rnd.nextInt(40) + 2;
    final rateP = rnd.nextInt(9000) + 100;
    final totalP = q * rateP;
    var damaged = false;
    final text = {
      'qty': '$q',
      'rate': _m(rateP / 100),
      'total': _m(totalP / 100),
      'mrp': _m(rateP * 1.3 / 100),
    };
    var kept = 0;
    for (var c = 0; c < roles.length; c++) {
      final role = roles[c];
      if (rnd.nextInt(100) < 5 && !(c == roles.length - 1 && kept == 0)) {
        if (role != 'mrp') damaged = true;
        continue;
      }
      var s = text[role]!;
      if ((role == 'rate' || role == 'total') && rnd.nextInt(100) < 10) {
        s = s.replaceFirst('.', ',');
      }
      if (rnd.nextInt(100) < 6) s = '$s)';
      final wd = 14.0 * s.length;
      add(s, right(c) - wd + (rnd.nextDouble() - 0.5) * 6, y, wd);
      kept++;
    }
    truth.add(Truth(q, rateP, totalP, damaged));
  }
  final fy = 240.0 + n * 70 + 40;
  add('Total', 100, fy, 100);
  add('123.45', right(0) - 90, fy, 90);
  return (
    words: words,
    truth: truth,
    info: 'header=$header n=$n roles=$roles'
  );
}

List<OcrWord> garbage(int seed) {
  final rnd = Random(seed);
  final words = <OcrWord>[];
  for (var i = 0; i < 7; i++) {
    final y = 240.0 + i * 70;
    words.add(OcrWord('Item $i', 100, y, 250, y + 30));
    for (var c = 0; c < 3; c++) {
      final s = (rnd.nextDouble() * 5000 + 1).toStringAsFixed(2);
      final x = 700.0 + c * 300;
      words.add(OcrWord(s, x - 14.0 * s.length, y, x, y + 30));
    }
  }
  words.add(const OcrWord('Total', 100, 800, 200, 830));
  return words;
}

void main() {
  test('diagnose: seeds with a wrong line count or unclear columns', () {
    final bad = <String>[];
    var shown = 0;
    for (var seed = 0; seed < 300; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words);
      if (tr == null) {
        bad.add('seed $seed: NO TABLE  ${g.info}');
        continue;
      }
      final wrongCount = tr.lines.length != g.truth.length;
      if (wrongCount || !tr.confident) {
        bad.add('seed $seed: got ${tr.lines.length} want ${g.truth.length} '
            'confident=${tr.confident} roles=${tr.roles.byRole} '
            'fit ${tr.roles.fitRows}/${tr.roles.evaluated} '
            'table rows ${tr.layout.start}-${tr.layout.end} of '
            '${tr.rows.length} columns '
            '${[for (final c in tr.layout.columns) '${c.left.round()}-${c.right.round()} ${c.role}']}'
            '  ${g.info}');
        if (shown++ < 2) {
          for (var i = 0; i < tr.rows.length; i++) {
            bad.add('    row $i: ${tr.rows[i].text}');
          }
        }
      }
    }
    print('--- ${bad.where((e) => e.startsWith('seed')).length} failing seeds');
    bad.forEach(print);
  });

  test('300 three-column bills: verified lines are exact', () {
    var lines = 0, unverified = 0;
    for (var seed = 0; seed < 300; seed++) {
      final g = gen(seed);
      final tr = readTable(g.words);
      expect(tr, isNotNull, reason: 'seed $seed: no table  ${g.info}');
      expect(tr!.confident, true,
          reason: 'seed $seed: not confident ${tr.roles.byRole} '
              'fit ${tr.roles.fitRows}/${tr.roles.evaluated}  ${g.info}');
      expect(tr.lines.length, g.truth.length,
          reason: 'seed $seed: line count  ${g.info}');
      for (var i = 0; i < g.truth.length; i++) {
        final l = tr.lines[i], t = g.truth[i];
        final tag = 'seed $seed row $i (damaged ${t.damaged}) got q=${l.qty} '
            'r=${l.ratePaise} t=${l.totalPaise} ${l.repairs} '
            'want q=${t.q} r=${t.rate} t=${t.total}  ${g.info}';
        expect(RegExp('^Item $i( |\$)').hasMatch(l.name), true,
            reason: 'name: $tag');
        lines++;
        if (l.verified) {
          expect([l.qty, l.ratePaise, l.totalPaise], [t.q, t.rate, t.total],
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

  test('three columns that do not add up are never verified', () {
    for (var seed = 0; seed < 100; seed++) {
      final tr = readTable(garbage(seed));
      if (tr == null) continue;
      expect(tr.lines.where((l) => l.verified), isEmpty,
          reason: 'seed $seed: verified a line of random numbers');
    }
  });
}
