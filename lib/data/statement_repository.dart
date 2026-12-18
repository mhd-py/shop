import 'database.dart';
import 'tables/ledger_entries.dart';

/// One pending bill (or credit) that still makes up the customer's balance.
class PendingLine {
  const PendingLine({
    required this.label,
    required this.date,
    required this.billAmountPaise,
    required this.pendingPaise,
    required this.daysOld,
    this.billId,
  });

  /// "Bill 20261126-003", "Earlier bill", "Credit: note" or "Earlier balance".
  final String label;

  /// Null for "Earlier balance".
  final DateTime? date;

  /// Bill amount after returns.
  final int billAmountPaise;

  /// Part of it still unpaid (oldest bills may be part-paid).
  final int pendingPaise;
  final int daysOld;
  final int? billId;
}

class PendingStatement {
  const PendingStatement({
    required this.customerName,
    required this.phone,
    required this.balancePaise,
    required this.lines,
    required this.generatedAt,
  });
  final String customerName;
  final String phone;
  final int balancePaise;
  final List<PendingLine> lines;
  final DateTime generatedAt;
}

class _Item {
  _Item(this.entry, this.effective);
  final LedgerEntry entry;
  final int effective;
}

/// Pure calculation, so it can be tested without a database.
///
/// Returns and cancels are already in the ledger as billReturn entries, so a
/// bill's effective credit is its credit minus those returns. Payments are
/// then taken off the oldest credits first. Oldest line first in the result.
List<PendingLine> computePending({
  required int balancePaise,
  required List<LedgerEntry> entries,
  required Map<int, String> billNumbers,
  required DateTime now,
}) {
  if (balancePaise <= 0) return const [];
  final sorted = [...entries]..sort((a, b) => a.id.compareTo(b.id));

  final returned = <int, int>{};
  for (final e in sorted) {
    final id = e.billId;
    if (e.type == LedgerType.billReturn && id != null) {
      returned[id] = (returned[id] ?? 0) + e.amountPaise;
    }
  }

  final items = <_Item>[];
  var total = 0;
  for (final e in sorted) {
    if (e.type != LedgerType.credit) continue;
    final id = e.billId;
    var eff = id == null ? e.amountPaise : e.amountPaise - (returned[id] ?? 0);
    if (eff < 0) eff = 0;
    if (eff == 0) continue;
    items.add(_Item(e, eff));
    total += eff;
  }

  int days(DateTime d) => DateTime(now.year, now.month, now.day)
      .difference(DateTime(d.year, d.month, d.day))
      .inDays;

  final lines = <PendingLine>[];
  var paid = total - balancePaise;
  if (paid < 0) {
    // Balance is higher than the entries explain: keep the total correct.
    lines.add(PendingLine(
      label: 'Earlier balance',
      date: null,
      billAmountPaise: -paid,
      pendingPaise: -paid,
      daysOld: 0,
    ));
    paid = 0;
  }

  for (final it in items) {
    if (paid >= it.effective) {
      paid -= it.effective;
      continue;
    }
    final pending = it.effective - paid;
    paid = 0;
    final id = it.entry.billId;
    final note = it.entry.note?.trim();
    final label = id == null
        ? (note == null || note.isEmpty ? 'Credit' : 'Credit: $note')
        : (billNumbers[id] == null ? 'Earlier bill' : 'Bill ${billNumbers[id]}');
    lines.add(PendingLine(
      label: label,
      date: it.entry.createdAt,
      billAmountPaise: it.effective,
      pendingPaise: pending,
      daysOld: days(it.entry.createdAt),
      billId: id,
    ));
  }
  return lines;
}

class StatementRepository {
  StatementRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Null when the customer does not exist.
  Future<PendingStatement?> build(int customerId) async {
    final c = await (_db.select(_db.customers)
          ..where((t) => t.id.equals(customerId)))
        .getSingleOrNull();
    if (c == null) return null;
    final entries = await (_db.select(_db.ledgerEntries)
          ..where((t) => t.customerId.equals(customerId)))
        .get();
    final ids = {
      for (final e in entries)
        if (e.billId != null) e.billId!,
    }.toList();
    final numbers = <int, String>{};
    if (ids.isNotEmpty) {
      final bills = await (_db.select(_db.bills)
            ..where((t) => t.id.isIn(ids)))
          .get();
      for (final b in bills) {
        numbers[b.id] = b.billNumber;
      }
    }
    final now = _clock();
    return PendingStatement(
      customerName: c.name,
      phone: c.phone,
      balancePaise: c.balancePaise,
      lines: computePending(
        balancePaise: c.balancePaise,
        entries: entries,
        billNumbers: numbers,
        now: now,
      ),
      generatedAt: now,
    );
  }
}
