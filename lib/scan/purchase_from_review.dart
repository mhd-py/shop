import '../data/purchase_repository.dart';
import 'review_model.dart';

/// Turns the ticked review lines into what the purchase repository saves.
/// The bill counts as verified only when every line was verified by the
/// reader, the columns were clear, no line seems missing, and the lines add
/// up to a printed total.
PurchaseInput purchaseFromReview({
  required List<ReviewLine> lines,
  required ReviewResult result,
  String? photoHash,
}) {
  final sum = lines.fold(0, (a, l) => a + l.qty * l.costPiecePaise);
  final green = checkStatus(sum, result.candidates) == CheckStatus.green;
  int? printed;
  for (final c in result.candidates) {
    if ((c - sum).abs() <= 100) printed = c;
  }
  return PurchaseInput(
    lines: [
      for (final l in lines)
        PurchaseLine(
          productId: l.productId,
          name: l.name,
          qty: l.qty,
          costPiecePaise: l.costPiecePaise,
          mrpPaise: l.mrpPaise,
        ),
    ],
    supplierGstin: result.supplierGstin,
    supplierName: result.supplierName ?? '',
    invoiceNo: result.invoiceNo,
    billDate: result.billDate,
    printedTotalPaise: printed,
    photoHash: photoHash,
    verified: lines.isNotEmpty &&
        lines.every((l) => l.verified) &&
        !result.columnsUnclear &&
        result.missingRows == 0 &&
        green,
  );
}
