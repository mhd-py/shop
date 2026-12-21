import 'package:drift/drift.dart';

import 'database.dart';
import 'tables/ledger_entries.dart';

class OverdueItem {
  const OverdueItem({
    required this.customer,
    required this.days,
    required this.neverPaid,
  });
  final Customer customer;

  /// Whole days since the last payment, or since the first credit of the
  /// current debt when nothing has been paid on it yet.
  final int days;
  final bool neverPaid;

  DateTime? get lastReminded => customer.lastRemindedAt;

  /// Overdue when either limit is reached.
  static const dayLimit = 7;
  static const amountLimitPaise = 65000;

  bool get isLate => days >= dayLimit;
  bool get isBig => customer.balancePaise > amountLimitPaise;
  bool get isOverdue => isLate || isBig;
}

class OverdueRepository {
  OverdueRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Calendar days between two moments (time of day ignored).
  static int daysBetween(DateTime from, DateTime to) {
    final a = DateTime.utc(from.year, from.month, from.day);
    final b = DateTime.utc(to.year, to.month, to.day);
    return b.difference(a).inDays;
  }

  /// [entries] must be in ascending id order. Customers who owe nothing are
  /// skipped. The count restarts whenever a balance reached zero.
  /// Result is sorted: most days first, then by name.
  static List<OverdueItem> compute(
    List<Customer> customers,
    List<LedgerEntry> entries,
    DateTime now,
  ) {
    final byCustomer = <int, List<LedgerEntry>>{};
    for (final e in entries) {
      byCustomer.putIfAbsent(e.customerId, () => []).add(e);
    }
    final out = <OverdueItem>[];
    for (final c in customers) {
      if (c.balancePaise <= 0) continue;
      DateTime? periodStart;
      DateTime? lastPay;
      for (final e in byCustomer[c.id] ?? const <LedgerEntry>[]) {
        if (e.type == LedgerType.credit && periodStart == null) {
          periodStart = e.createdAt;
        }
        if (e.type == LedgerType.partialPayment ||
            e.type == LedgerType.fullPayment) {
          lastPay = e.createdAt;
        }
        if (e.balanceAfterPaise == 0) {
          periodStart = null;
          lastPay = null;
        }
      }
      final since = lastPay ?? periodStart ?? c.createdAt;
      out.add(OverdueItem(
        customer: c,
        days: daysBetween(since, now),
        neverPaid: lastPay == null,
      ));
    }
    out.sort((a, b) {
      final d = b.days.compareTo(a.days);
      return d != 0
          ? d
          : a.customer.name
              .toLowerCase()
              .compareTo(b.customer.name.toLowerCase());
    });
    return out;
  }

  /// Everyone who owes money. Any ledger change also changes the customer's
  /// balance, so watching customers is enough to stay up to date.
  Stream<List<OverdueItem>> watch() {
    final q = _db.select(_db.customers)
      ..where((t) => t.balancePaise.isBiggerThanValue(0));
    return q.watch().asyncMap((cs) async {
      if (cs.isEmpty) return const <OverdueItem>[];
      final entries = await (_db.select(_db.ledgerEntries)
            ..where((t) => t.customerId.isIn(cs.map((c) => c.id).toList()))
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
      return compute(cs, entries, _clock());
    });
  }

  /// Call only when the owner confirmed from the preview.
  Future<void> markReminded(int customerId) =>
      (_db.update(_db.customers)..where((t) => t.id.equals(customerId)))
          .write(CustomersCompanion(lastRemindedAt: Value(_clock())));
}
