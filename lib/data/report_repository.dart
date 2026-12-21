import 'package:drift/drift.dart';

import 'database.dart';
import 'tables/bill_items.dart';
import 'tables/bills.dart';
import 'tables/ledger_entries.dart';

/// Half-open range: [start, end).
class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  factory DateRange.today(DateTime now) {
    final d = _day(now);
    return DateRange(d, DateTime(d.year, d.month, d.day + 1));
  }

  factory DateRange.yesterday(DateTime now) {
    final d = _day(now);
    return DateRange(DateTime(d.year, d.month, d.day - 1), d);
  }

  factory DateRange.last7Days(DateTime now) {
    final d = _day(now);
    return DateRange(DateTime(d.year, d.month, d.day - 6),
        DateTime(d.year, d.month, d.day + 1));
  }

  factory DateRange.thisMonth(DateTime now) => DateRange(
      DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1));

  /// The same number of days, just before this range.
  DateRange previous() {
    final days = (end.difference(start).inHours / 24).round();
    return DateRange(
        DateTime(start.year, start.month, start.day - days), start);
  }

  /// Last month, from the 1st up to today's day number (or its last day).
  factory DateRange.lastMonthSoFar(DateTime now) {
    final last = DateTime(now.year, now.month, 0).day;
    final day = now.day < last ? now.day : last;
    return DateRange(DateTime(now.year, now.month - 1, 1),
        DateTime(now.year, now.month - 1, day + 1));
  }

  /// Both days included.
  factory DateRange.days(DateTime from, DateTime to) {
    final a = _day(from);
    final b = _day(to);
    return DateRange(a, DateTime(b.year, b.month, b.day + 1));
  }
}

class SalesSummary {
  const SalesSummary({
    required this.totalPaise,
    required this.billCount,
    required this.cashPaise,
    required this.upiPaise,
    required this.khataPaise,
    required this.profitPaise,
    required this.billsWithoutCost,
  });
  final int totalPaise;
  final int billCount;
  final int cashPaise;
  final int upiPaise;
  final int khataPaise;

  /// Null when no sold item in the period has a cost (never a wrong number).
  final int? profitPaise;

  /// Bills in the period with at least one item that has no cost recorded.
  final int billsWithoutCost;

  int get averagePaise => billCount == 0 ? 0 : totalPaise ~/ billCount;
}

class KhataSummary {
  const KhataSummary({
    required this.outstandingPaise,
    required this.collectedPaise,
    required this.collectedCashPaise,
    required this.collectedUpiPaise,
    required this.topDebtors,
  });
  final int outstandingPaise;
  final int collectedPaise;
  final int collectedCashPaise;
  final int collectedUpiPaise;

  /// Older payments saved without cash/UPI.
  int get collectedOtherPaise =>
      collectedPaise - collectedCashPaise - collectedUpiPaise;
  final List<Customer> topDebtors;
}

class TopItem {
  const TopItem({
    required this.productId,
    required this.name,
    required this.salesPaise,
    required this.partialProfit,
    required this.pieces,
    required this.packs,
    required this.totalPieces,
    required this.profitPaise,
  });
  final int? productId;
  final String name;

  /// After returns and the bill discount.
  final int salesPaise;

  /// True when some of these sales have no cost, so profit leaves them out.
  final bool partialProfit;
  final int pieces;
  final int packs;

  /// Pieces + packs converted to pieces.
  final int totalPieces;

  /// Null when none of its lines has a cost.
  final int? profitPaise;
}

class DailySales {
  const DailySales(this.day, this.totalPaise);
  final DateTime day;
  final int totalPaise;
}

class ReorderItem {
  const ReorderItem(this.product, this.soldPieces, this.days, this.daysLeft);
  final Product product;
  final int soldPieces;

  /// Number of days the sales were counted over.
  final int days;

  /// Null when nothing was sold in those days.
  final int? daysLeft;
}

class ReportRepository {
  ReportRepository(this._db);
  final AppDatabase _db;

  /// THE ONE PLACE that decides which bills count in reports.
  /// Later: exclude cancelled bills here.
  Expression<bool> _validBill(Bills t, DateRange r) =>
      t.cancelledAt.isNull() &
      t.createdAt.isBiggerOrEqualValue(r.start) &
      t.createdAt.isSmallerThanValue(r.end);

  /// THE ONE PLACE that decides a bill's amount.
  /// Later: use the post-discount total here.
  int _billAmount(Bill b) => b.totalPaise - b.returnedPaise;

  Future<List<Bill>> _bills(DateRange r) =>
      (_db.select(_db.bills)..where((t) => _validBill(t, r))).get();

  Future<List<BillItem>> _items(DateRange r) async {
    final rows = await (_db.select(_db.billItems).join([
      innerJoin(_db.bills, _db.bills.id.equalsExp(_db.billItems.billId)),
    ])
          ..where(_validBill(_db.bills, r)))
        .get();
    return rows.map((e) => e.readTable(_db.billItems)).toList();
  }

  Future<SalesSummary> summary(DateRange r) async {
    final bills = await _bills(r);
    final items = await _items(r);

    var total = 0, cash = 0, upi = 0, khata = 0;
    for (final b in bills) {
      final a = _billAmount(b);
      total += a;
      switch (b.paymentMethod) {
        case PaymentMethod.cash:
          cash += a;
        case PaymentMethod.upi:
          upi += a;
        case PaymentMethod.khata:
          // Returns come off the Khata part first.
          final paid = b.cashPaise + b.upiPaise;
          final kept = paid < a ? paid : a;
          if (b.cashPaise > 0) {
            cash += kept;
          } else {
            upi += kept;
          }
          khata += a - kept;
        case PaymentMethod.split:
          final c =
              (a * b.cashPaise * 2 + b.totalPaise) ~/ (b.totalPaise * 2);
          cash += c;
          upi += a - c;
      }
    }

    var profit = 0;
    var costed = 0;
    var discounts = 0;
    final uncosted = <int>{};
    for (final i in items) {
      final c = i.costPaise;
      if (c == null) {
        uncosted.add(i.billId);
      } else {
        final left = i.quantity - i.returnedQty;
        profit += _prorate(i.lineTotalPaise, left, i.quantity) -
            _prorate(c, left, i.quantity);
        costed++;
      }
    }

    for (final b in bills) {
      if (uncosted.contains(b.id)) continue;
      discounts += (b.discountPaise * (b.totalPaise - b.returnedPaise) * 2 +
              b.totalPaise) ~/
          (b.totalPaise * 2);
    }

    return SalesSummary(
      totalPaise: total,
      billCount: bills.length,
      cashPaise: cash,
      upiPaise: upi,
      khataPaise: khata,
      profitPaise: costed == 0 ? null : profit - discounts,
      billsWithoutCost: uncosted.length,
    );
  }

  Future<KhataSummary> khata(DateRange r, {int topCount = 5}) async {
    final customers = await _db.select(_db.customers).get();
    var outstanding = 0;
    for (final c in customers) {
      if (c.balancePaise > 0) outstanding += c.balancePaise;
    }
    final debtors = customers.where((c) => c.balancePaise > 0).toList()
      ..sort((a, b) => b.balancePaise.compareTo(a.balancePaise));

    final entries = await (_db.select(_db.ledgerEntries)
          ..where((t) =>
              t.createdAt.isBiggerOrEqualValue(r.start) &
              t.createdAt.isSmallerThanValue(r.end)))
        .get();
    var collected = 0, byCash = 0, byUpi = 0;
    for (final e in entries) {
      if (e.type == LedgerType.partialPayment ||
          e.type == LedgerType.fullPayment) {
        collected += e.amountPaise;
        if (e.method == LedgerMethod.cash) byCash += e.amountPaise;
        if (e.method == LedgerMethod.upi) byUpi += e.amountPaise;
      }
    }

    return KhataSummary(
      outstandingPaise: outstanding,
      collectedPaise: collected,
      collectedCashPaise: byCash,
      collectedUpiPaise: byUpi,
      topDebtors: debtors.take(topCount).toList(),
    );
  }

  Future<List<TopItem>> _aggregateItems(DateRange r) async {
    final items = await _items(r);
    final products = {
      for (final p in await _db.select(_db.products).get()) p.id: p,
    };
    final map = <String, _Acc>{};
    final bills = {for (final b in await _bills(r)) b.id: b};
    for (final i in items) {
      final key = i.productId?.toString() ?? 'n:${i.productName}';
      final left = i.quantity - i.returnedQty;
      if (left <= 0) continue;
      final acc = map.putIfAbsent(key, () => _Acc(i.productId, i.productName));
      // This line's share of what was actually charged after the discount.
      final b = bills[i.billId]!;
      final net = _prorate(_prorate(i.lineTotalPaise, left, i.quantity),
          b.totalPaise, b.totalPaise + b.discountPaise);
      acc.sales += net;
      if (i.unit == SaleUnit.pack) {
        acc.packs += left;
        final size = products[i.productId]?.packSize ?? 1;
        acc.totalPieces += left * (size < 1 ? 1 : size);
      } else {
        acc.pieces += left;
        acc.totalPieces += left;
      }
      final c = i.costPaise;
      if (c != null) {
        acc.profit =
            (acc.profit ?? 0) + net - _prorate(c, left, i.quantity);
      } else {
        acc.uncosted = true;
      }
    }
    return map.values
        .map((a) => TopItem(
              productId: a.productId,
              name: a.name,
              salesPaise: a.sales,
              partialProfit: a.uncosted && a.profit != null,
              pieces: a.pieces,
              packs: a.packs,
              totalPieces: a.totalPieces,
              profitPaise: a.profit,
            ))
        .toList();
  }

  /// Every item sold in the range.
  Future<List<TopItem>> itemSales(DateRange r) => _aggregateItems(r);

  /// Current products with no sales in the range, most stock first.
  Future<List<Product>> unsold(DateRange r) async {
    final sold = {for (final i in await _aggregateItems(r)) i.productId};
    final products = await _db.select(_db.products).get();
    return products.where((p) => !sold.contains(p.id)).toList()
      ..sort((a, b) => b.stock.compareTo(a.stock));
  }

  Future<List<TopItem>> topByQuantity(DateRange r, {int limit = 5}) async {
    final all = await _aggregateItems(r);
    all.sort((a, b) => b.totalPieces.compareTo(a.totalPieces));
    return all.take(limit).toList();
  }

  /// Only items with a known profit.
  Future<List<TopItem>> topByProfit(DateRange r, {int limit = 5}) async {
    final all =
        (await _aggregateItems(r)).where((a) => a.profitPaise != null).toList();
    all.sort((a, b) => b.profitPaise!.compareTo(a.profitPaise!));
    return all.take(limit).toList();
  }

  /// Products at or below [threshold], lowest stock first.
  Future<List<Product>> lowStock(int threshold) => (_db.select(_db.products)
        ..where((t) => t.stock.isSmallerOrEqualValue(threshold))
        ..orderBy([(t) => OrderingTerm.asc(t.stock)]))
      .get();

  /// Products that sell out within 7 days at the recent rate, or are at or
  /// below [threshold]. The rate uses the last 30 days, or fewer if the first
  /// bill is newer than that.
  Future<List<ReorderItem>> reorderList(DateTime now, int threshold) async {
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    var start = DateTime(now.year, now.month, now.day - 29);
    final first = await (_db.select(_db.bills)
          ..where((t) => t.cancelledAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
          ..limit(1))
        .getSingleOrNull();
    if (first != null && first.createdAt.isAfter(start)) {
      final f = first.createdAt;
      start = DateTime(f.year, f.month, f.day);
    }
    var days = (today.difference(start).inHours / 24).round() + 1;
    if (days < 1) days = 1;

    final products = await _db.select(_db.products).get();
    final sizes = {for (final p in products) p.id: p.packSize};
    final sold = <int, int>{};
    for (final i in await _items(DateRange(start, end))) {
      final id = i.productId;
      if (id == null) continue;
      final size = i.unit == SaleUnit.pack ? sizes[id] ?? 1 : 1;
      sold[id] = (sold[id] ?? 0) + (i.quantity - i.returnedQty) * size;
    }

    final out = <ReorderItem>[];
    for (final p in products) {
      final n = sold[p.id] ?? 0;
      final left = n > 0 ? p.stock * days ~/ n : null;
      if ((left != null && left < 7) || p.stock <= threshold) {
        out.add(ReorderItem(p, n, days, left));
      }
    }
    // Soonest first; items without recent sales go last.
    out.sort((a, b) {
      final c = (a.daysLeft ?? 100000).compareTo(b.daysLeft ?? 100000);
      return c != 0 ? c : a.product.stock.compareTo(b.product.stock);
    });
    return out;
  }

  /// Stock valued at cost price (per piece).
  Future<int> stockValueAtCost() async {
    var sum = 0;
    for (final p in await _db.select(_db.products).get()) {
      final sz = p.packSize < 1 ? 1 : p.packSize;
      sum += (p.stock * p.costPaise * 2 + sz) ~/ (sz * 2);
    }
    return sum;
  }

  /// One entry per day in the range (zero for days without sales).
  Future<List<DailySales>> dailySales(DateRange r) async {
    final bills = await _bills(r);
    final byDay = <DateTime, int>{};
    for (final b in bills) {
      final d = DateTime(b.createdAt.year, b.createdAt.month, b.createdAt.day);
      byDay[d] = (byDay[d] ?? 0) + _billAmount(b);
    }
    final out = <DailySales>[];
    var d = r.start;
    while (d.isBefore(r.end)) {
      out.add(DailySales(d, byDay[d] ?? 0));
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return out;
  }
}

class _Acc {
  _Acc(this.productId, this.name);
  final int? productId;
  int sales = 0;
  bool uncosted = false;
  final String name;
  int pieces = 0;
  int packs = 0;
  int totalPieces = 0;
  int? profit;
}

/// value * keep / of, rounded to the nearest paisa.
int _prorate(int value, int keep, int of) =>
    of == 0 ? 0 : (value * keep * 2 + of) ~/ (of * 2);
