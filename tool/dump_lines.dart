// ignore_for_file: avoid_print
import 'dart:io';

import 'package:shop/scan/line_solver.dart';
import 'package:shop/scan/ocr_dump.dart';

/// Usage: dart run tool/dump_lines.dart test/fixtures/bill1.txt
void main(List<String> args) {
  final words = parseDumpWords(File(args.first).readAsStringSync());
  for (final r in groupRows(words, estimateSlope(words))) {
    final l = solveRow(r);
    print(l == null
        ? 'UNSOLVED | ${r.text}'
        : '${l.qty} x ${l.ratePaise} = ${l.grossPaise} +${l.gstPercent}% '
            '= ${l.totalPaise}${l.glued ? " GLUED" : ""}'
            '${l.ambiguous ? " AMBIGUOUS" : ""} | ${l.name}');
  }
}
