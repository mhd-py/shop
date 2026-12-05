import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shop/scan/bill_info.dart';
import 'package:shop/scan/line_solver.dart';
import 'package:shop/scan/ocr_dump.dart';

List<OcrRow> rowsOf(String path) {
  final words = parseDumpWords(File(path).readAsStringSync());
  return groupRows(words, estimateSlope(words));
}

int lineSum(List<OcrRow> rows) => rows
    .map(solveRow)
    .whereType<SolvedLine>()
    .fold(0, (a, l) => a + l.totalPaise);

void main() {
  test('GSTIN check character', () {
    expect(gstinChecksumOk('32AARFT4615P1ZL'), true);
    expect(gstinChecksumOk('32AARFT4615P1ZK'), false);
  });

  test('date reading', () {
    expect(parseBillDate('23/112026'), DateTime(2026, 11, 23));
    expect(parseBillDate('23/11/2026'), DateTime(2026, 11, 23));
    expect(parseBillDate('31/02/2026'), null);
  });

  test('bill 2: supplier, GSTIN, invoice, date, printed total', () {
    final rows = rowsOf('test/fixtures/bill2_full.txt');
    final info = readBillInfo(rows);
    expect(info.supplierName, 'TRENDS TODAY BOOKS (KALPETTA) LLP');
    expect(info.gstins.length, 1);
    expect(info.gstins.first.value, '32AARFT4615P1ZL');
    expect(info.gstins.first.checksumOk, true);
    expect(info.invoiceNo, 'A4048/24-25');
    expect(info.date, DateTime(2026, 11, 23));
    expect(info.totalCandidates, contains(31800));
    expect(pickPrintedTotal(info.totalCandidates, lineSum(rows)), 31800);
  });

  test('bill 1: no header in the crop, printed total found', () {
    final rows = rowsOf('test/fixtures/bill1_full.txt');
    final info = readBillInfo(rows);
    expect(info.supplierName, null);
    expect(info.gstins, isEmpty);
    expect(info.invoiceNo, null);
    expect(info.date, null);
    expect(pickPrintedTotal(info.totalCandidates, lineSum(rows)), 69794);
  });
}
