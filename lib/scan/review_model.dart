import 'bill_checks.dart';
import 'bill_info.dart';
import 'ocr_dump.dart';
import 'product_match.dart';
import 'table_reader.dart';

enum CheckStatus { green, orange, red }

/// One line on the review screen. Money in paise, qty in pieces.
class ReviewLine {
  ReviewLine({
    required this.name,
    required this.qty,
    required this.costPiecePaise,
    this.mrpPaise,
    this.productId,
    this.suggestions = const [],
    this.ticked = true,
    this.verified = true,
    this.ambiguous = false,
    this.repairs = const [],
  });
  String name;
  int qty;

  /// Line total (GST included) divided by qty.
  int costPiecePaise;
  int? mrpPaise;

  /// Chosen existing product. Null means "new product".
  int? productId;
  final List<ProductSuggestion> suggestions;
  bool ticked;

  /// The reader checked the maths for this line.
  final bool verified, ambiguous;

  /// What had to be repaired to read this line.
  final List<String> repairs;
}

class ReviewResult {
  ReviewResult(
    this.lines,
    this.sumPaise,
    this.printedPaise,
    this.status,
    this.candidates, {
    this.readFailed = false,
    this.notes = const [],
    this.missingRows = 0,
    this.columnsUnclear = false,
  });
  final List<ReviewLine> lines;
  final int sumPaise;
  final int? printedPaise;
  final CheckStatus status;

  /// Possible printed grand totals found below the table.
  final List<int> candidates;

  /// No item table could be found in the photo.
  final bool readFailed;

  /// Warnings from the extra checks (missing lines, GST).
  final List<String> notes;

  /// Lines the serial numbers say are missing.
  final int missingRows;

  /// The reader was not sure which column is which.
  final bool columnsUnclear;
}

/// Green: line sum matches the printed total (within Rs 1).
/// Orange: no printed total was read. Red: totals were read but none matches.
CheckStatus checkStatus(int sumPaise, List<int> candidates) {
  if (candidates.isEmpty) return CheckStatus.orange;
  return candidates.any((c) => (c - sumPaise).abs() <= 100)
      ? CheckStatus.green
      : CheckStatus.red;
}

ReviewResult buildReview(List<OcrWord> words, List<MatchCandidate> products) {
  final tr = readTable(words);
  if (tr == null) {
    return ReviewResult(<ReviewLine>[], 0, null, CheckStatus.orange, <int>[],
        readFailed: true);
  }
  final info = readBillInfo(tr.rows, lastItemRow: tr.layout.end - 1);
  final lines = <ReviewLine>[];
  var sum = 0;
  for (final l in tr.lines) {
    final qty = l.qty ?? 0;
    final total = l.totalPaise;
    if (total != null) sum += total;
    final cost = (total != null && qty > 0) ? (total / qty).round() : 0;
    final sug = l.name.isEmpty
        ? <ProductSuggestion>[]
        : suggestProducts(l.name, products);
    lines.add(ReviewLine(
      name: l.name,
      qty: qty,
      costPiecePaise: cost,
      mrpPaise: l.mrpPaise,
      productId: sug.isNotEmpty && sug.first.exact ? sug.first.id : null,
      suggestions: sug,
      ticked: l.verified && tr.confident,
      verified: l.verified,
      ambiguous: l.ambiguous,
      repairs: l.repairs,
    ));
  }
  int? printed;
  for (final c in info.totalCandidates) {
    if ((c - sum).abs() <= 100) printed = c;
  }
  var lineGst = 0;
  for (final l in tr.lines) {
    if (l.grossPaise != null && l.totalPaise != null) {
      lineGst += l.totalPaise! - l.grossPaise!;
    }
  }
  final serial = maxSerial(tr.rows, tr.layout.start, tr.layout.end);
  final missing = missingRows(serial, tr.lines.length);
  final gst = gstMatches(tr.rows, tr.layout.end, lineGst);
  final notes = <String>[
    if (missing > 0)
      '$missing line(s) may be missing: serial numbers go up to $serial',
    if (gst == false) 'GST on the lines does not match the tax on the bill',
    if (!tr.confident) 'Columns unclear: check every line',
  ];
  return ReviewResult(
      lines, sum, printed, checkStatus(sum, info.totalCandidates),
      info.totalCandidates,
      notes: notes, missingRows: missing, columnsUnclear: !tr.confident);
}
