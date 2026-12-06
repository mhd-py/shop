import 'text_utils.dart' show isNumericToken, numbersIn;
import 'ocr_dump.dart';
import 'table_layout.dart' show isPlainNumber;

/// Highest serial number printed at the start of an item row, or null.
/// Serials may be missing on some rows, so only the highest one counts.
int? maxSerial(List<OcrRow> rows, int start, int end) {
  int? best;
  for (var i = start; i < end && i < rows.length; i++) {
    final ws = rows[i].words;
    // A row without a name word could start with a quantity, so skip it.
    if (ws.isEmpty || ws.every((w) => isNumericToken(w.text))) continue;
    final f = ws.first.text;
    int? v;
    if (RegExp(r'^\d{1,3}$').hasMatch(f)) {
      v = int.parse(f);
    } else {
      final m = RegExp(r'^(\d{1,2})\|?(?=[A-Za-z])').firstMatch(f);
      if (m != null) v = int.parse(m[1]!);
    }
    if (v != null && v > 0 && (best == null || v > best)) best = v;
  }
  return best;
}

/// How many lines the serial numbers say are missing (0 when none or unknown).
int missingRows(int? serial, int linesRead) =>
    serial != null && serial > linesRead ? serial - linesRead : 0;

/// Does the GST of the lines match a tax figure printed below the table?
/// True when one printed amount, or the sum of two (CGST + SGST), is within
/// Rs 1 of [lineGstPaise]. Null when it cannot be told.
bool? gstMatches(List<OcrRow> rows, int from, int lineGstPaise) {
  if (lineGstPaise <= 0) return null;
  final vals = <int>[];
  for (var i = from; i < rows.length; i++) {
    for (final w in rows[i].words) {
      if (!isPlainNumber(w.text)) continue;
      final t = w.text.replaceAll(RegExp(r'^[(|]+|[)|]+$'), '');
      if (!RegExp(r'[.,]\d{2}$').hasMatch(t)) continue;
      for (final n in numbersIn(w.text)) {
        vals.add((n * 100).round());
      }
    }
  }
  if (vals.isEmpty) return null;
  for (var a = 0; a < vals.length; a++) {
    if ((vals[a] - lineGstPaise).abs() <= 100) return true;
    for (var b = a + 1; b < vals.length; b++) {
      if ((vals[a] + vals[b] - lineGstPaise).abs() <= 100) return true;
    }
  }
  return false;
}
