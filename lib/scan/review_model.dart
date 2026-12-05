import 'line_solver.dart';
import 'ocr_dump.dart';
import 'product_match.dart';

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
    this.glued = false,
    this.ambiguous = false,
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
  final bool glued, ambiguous;
}

class ReviewResult {
  const ReviewResult(this.lines, this.sumPaise, this.printedPaise, this.status);
  final List<ReviewLine> lines;
  final int sumPaise;
  final int? printedPaise;
  final CheckStatus status;
}

/// Green: line sum matches the printed total (within Rs 1).
/// Orange: no printed total was read. Red: totals were read but none matches.
CheckStatus checkStatus(int sumPaise, List<int> candidates) {
  if (candidates.isEmpty) return CheckStatus.orange;
  return candidates.any((c) => (c - sumPaise).abs() <= 100)
      ? CheckStatus.green
      : CheckStatus.red;
}

ReviewResult buildReview(
  List<OcrRow> rows,
  List<MatchCandidate> products,
  List<int> totalCandidates,
) {
  final lines = <ReviewLine>[];
  var sum = 0;
  for (final r in rows) {
    final l = solveRow(r);
    if (l == null) continue;
    sum += l.totalPaise;
    final sug = suggestProducts(l.name, products);
    lines.add(ReviewLine(
      name: l.name,
      qty: l.qty,
      costPiecePaise: (l.totalPaise / l.qty).round(),
      mrpPaise: l.mrpPaise,
      productId: sug.isNotEmpty && sug.first.exact ? sug.first.id : null,
      suggestions: sug,
      ticked: !l.ambiguous,
      glued: l.glued,
      ambiguous: l.ambiguous,
    ));
  }
  final status = checkStatus(sum, totalCandidates);
  int? printed;
  for (final c in totalCandidates) {
    if ((c - sum).abs() <= 100) printed = c;
  }
  return ReviewResult(lines, sum, printed, status);
}
