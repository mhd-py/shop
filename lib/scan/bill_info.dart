import 'line_solver.dart';
import 'ocr_dump.dart';

class Gstin {
  const Gstin(this.value, this.checksumOk);
  final String value;
  final bool checksumOk;
}

/// Bill-level facts read from the header and footer. Missing means null/empty.
class BillInfo {
  const BillInfo({
    this.supplierName,
    this.gstins = const [],
    this.invoiceNo,
    this.date,
    this.totalCandidates = const [],
  });
  final String? supplierName;
  final List<Gstin> gstins;
  final String? invoiceNo;
  final DateTime? date;

  /// Possible printed grand totals in paise, from rows below the items.
  final List<int> totalCandidates;
}

const _chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// GSTIN check character (mod 36), the last of its 15 characters.
bool gstinChecksumOk(String g) {
  if (g.length != 15) return false;
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final v = _chars.indexOf(g[i]);
    if (v < 0) return false;
    final p = v * (i.isEven ? 1 : 2);
    sum += p ~/ 36 + p % 36;
  }
  return _chars[(36 - sum % 36) % 36] == g[14];
}

final _gstinRe = RegExp(r'\b\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]\b');

/// Reads "23/11/2026" and also "23/112026" (a slash lost by OCR).
DateTime? parseBillDate(String s) {
  final m = RegExp(r'(\d{1,2})[/.\-](\d{1,2})[/.\-]?(\d{4})').firstMatch(s);
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  if (y < 2000 || y > 2100) return null;
  final dt = DateTime(y, mo, d);
  return dt.year == y && dt.month == mo && dt.day == d ? dt : null;
}

String _norm(String w) =>
    w.toLowerCase().replaceAll(RegExp(r'[.:]+$'), '').replaceAll(RegExp(r'^[.:]+'), '');

BillInfo readBillInfo(List<OcrRow> rows) {
  // Last row that solves as an item line.
  var lastItem = -1;
  for (var i = 0; i < rows.length; i++) {
    if (solveRow(rows[i]) != null) lastItem = i;
  }

  final gstins = <Gstin>[];
  String? invoice, supplier;
  DateTime? date;
  final totals = <int>[];

  for (var i = 0; i < rows.length; i++) {
    final ws = rows[i].words;
    final text = rows[i].text;

    for (final m in _gstinRe.allMatches(text)) {
      final g = m[0]!;
      if (!gstins.any((e) => e.value == g)) {
        gstins.add(Gstin(g, gstinChecksumOk(g)));
      }
    }

    for (var k = 0; k < ws.length; k++) {
      final w = _norm(ws[k].text);
      if (invoice == null &&
          w == 'no' &&
          k > 0 &&
          k + 1 < ws.length &&
          const {'bill', 'invoice', 'inv'}.contains(_norm(ws[k - 1].text))) {
        invoice = ws[k + 1].text.replaceAll(RegExp(r'^[:]+'), '');
      }
      if (date == null && w == 'date') {
        date = parseBillDate(ws.skip(k + 1).map((e) => e.text).join(' '));
      }
      if (supplier == null &&
          w == 'for' &&
          k + 1 < ws.length &&
          RegExp(r'^[A-Z]').hasMatch(ws[k + 1].text)) {
        supplier = ws.skip(k + 1).map((e) => e.text).join(' ');
      }
    }

    if (i > lastItem && lastItem >= 0 && ws.any((e) => _norm(e.text) == 'total')) {
      for (var k = ws.length - 1; k >= 0; k--) {
        if (!isNumericToken(ws[k].text)) continue;
        final n = numbersIn(ws[k].text);
        if (n.isNotEmpty && n.last > 0) totals.add((n.last * 100).round());
        break;
      }
    }
  }

  return BillInfo(
    supplierName: supplier,
    gstins: gstins,
    invoiceNo: invoice,
    date: date,
    totalCandidates: totals,
  );
}

/// The printed total that agrees with the line sum within Rs 1, or null.
int? pickPrintedTotal(List<int> candidates, int sumPaise) {
  int? best;
  for (final c in candidates) {
    final d = (c - sumPaise).abs();
    if (d <= 100 && (best == null || d < (best - sumPaise).abs())) best = c;
  }
  return best;
}
