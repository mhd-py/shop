import 'package:drift/drift.dart';

import '../core/money.dart';
import 'database.dart';
import 'product_repository.dart';
import 'stock_in_repository.dart';
import 'supplier_repository.dart';

/// A message that is safe to show to the shopkeeper.
class PurchaseException implements Exception {
  PurchaseException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum DuplicateKind { exact, soft }

class DuplicateInfo {
  const DuplicateInfo({
    required this.kind,
    required this.billId,
    required this.createdAt,
    required this.lineCount,
    required this.sumPaise,
    required this.reason,
  });
  final DuplicateKind kind;
  final int billId;
  final DateTime createdAt;
  final int lineCount, sumPaise;

  /// "same photo", "same invoice" or "same supplier, date, total and lines".
  final String reason;

  String get message {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final lines = lineCount == 1 ? '1 line' : '$lineCount lines';
    return kind == DuplicateKind.exact
        ? 'Already added on ${createdAt.day} ${m[createdAt.month - 1]}, '
            '$lines, ${formatRupees(sumPaise)}'
        : 'Looks like a bill you added on ${createdAt.day} '
            '${m[createdAt.month - 1]} ($lines, ${formatRupees(sumPaise)})';
  }
}

/// Thrown when the bill is already saved. Exact ones can never be added.
class PurchaseDuplicate implements Exception {
  PurchaseDuplicate(this.info);
  final DuplicateInfo info;
  @override
  String toString() => info.message;
}

/// One reviewed line. Qty is in pieces. Cost is per piece, GST included.
class PurchaseLine {
  const PurchaseLine({
    this.productId,
    required this.name,
    required this.qty,
    required this.costPiecePaise,
    this.mrpPaise,
  });
  final int? productId;
  final String name;
  final int qty, costPiecePaise;
  final int? mrpPaise;
}

class PurchaseInput {
  const PurchaseInput({
    required this.lines,
    this.supplierGstin,
    this.supplierName = '',
    this.invoiceNo,
    this.billDate,
    this.printedTotalPaise,
    this.photoHash,
    this.verified = false,
  });
  final List<PurchaseLine> lines;
  final String? supplierGstin;
  final String supplierName;
  final String? invoiceNo;
  final DateTime? billDate;
  final int? printedTotalPaise;
  final String? photoHash;

  /// Every ticked line was verified by the reader and the total matched.
  final bool verified;

  int get sumPaise => lines.fold(0, (a, l) => a + l.qty * l.costPiecePaise);
}

class PurchaseSaveResult {
  const PurchaseSaveResult(this.billId, this.added, this.updated);
  final int billId, added, updated;
}

class _Plan {
  _Plan(this.line, this.name, this.product, this.costUnit);
  final PurchaseLine line;
  final String name;
  final Product? product;
  final int costUnit;
}

/// A saved bill with its supplier name and lines, for the list screen.
class PurchaseBillView {
  const PurchaseBillView(this.bill, this.supplierName, this.items);
  final PurchaseBill bill;
  final String supplierName;
  final List<PurchaseItem> items;
}

class PurchaseRepository {
  PurchaseRepository(this._db)
      : _suppliers = SupplierRepository(_db),
        _stock = StockInRepository(_db);
  final AppDatabase _db;
  final SupplierRepository _suppliers;
  final StockInRepository _stock;

  /// supplier + invoice no. + date, or null when any of them is unknown.
  static String? dedupeKeyOf(
      int? supplierId, String? invoiceNo, DateTime? date) {
    final inv = (invoiceNo ?? '').toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (supplierId == null || inv.isEmpty || date == null) return null;
    String two(int n) => n.toString().padLeft(2, '0');
    return '$supplierId|$inv|${date.year}-${two(date.month)}-${two(date.day)}';
  }

  Future<DuplicateInfo> _info(
      PurchaseBill b, DuplicateKind kind, String reason) async {
    final items = await (_db.select(_db.purchaseItems)
          ..where((t) => t.billId.equals(b.id)))
        .get();
    return DuplicateInfo(
      kind: kind,
      billId: b.id,
      createdAt: b.createdAt,
      lineCount: items.length,
      sumPaise: b.sumPaise,
      reason: reason,
    );
  }

  Future<DuplicateInfo?> _duplicate(PurchaseInput i, int? supplierId) async {
    final hash = i.photoHash;
    if (hash != null && hash.isNotEmpty) {
      final r = await (_db.select(_db.purchaseBills)
            ..where((t) => t.undoneAt.isNull() & t.photoHash.equals(hash))
            ..limit(1))
          .get();
      if (r.isNotEmpty) return _info(r.first, DuplicateKind.exact, 'same photo');
    }
    final key = dedupeKeyOf(supplierId, i.invoiceNo, i.billDate);
    if (key != null) {
      final r = await (_db.select(_db.purchaseBills)
            ..where((t) => t.dedupeKey.equals(key))
            ..limit(1))
          .get();
      if (r.isNotEmpty) {
        return _info(r.first, DuplicateKind.exact, 'same invoice');
      }
    }
    final d = i.billDate;
    if (d != null) {
      final r = await (_db.select(_db.purchaseBills)
            ..where((t) =>
                t.undoneAt.isNull() &
                t.sumPaise.equals(i.sumPaise) &
                (supplierId == null
                    ? t.supplierId.isNull()
                    : t.supplierId.equals(supplierId))))
          .get();
      for (final b in r) {
        final bd = b.billDate;
        if (bd == null || bd.year != d.year || bd.month != d.month || bd.day != d.day) {
          continue;
        }
        final info = await _info(
            b, DuplicateKind.soft, 'same supplier, date, total and lines');
        if (info.lineCount == i.lines.length) return info;
      }
    }
    return null;
  }

  /// Is this bill already saved? Does not change anything.
  Future<DuplicateInfo?> findDuplicate(PurchaseInput input) async {
    final g = input.supplierGstin;
    final s = (g == null || g.isEmpty) ? null : await _suppliers.findByGstin(g);
    return _duplicate(input, s?.id);
  }

  Future<Product?> _byKey(String name) => (_db.select(_db.products)
        ..where((t) => t.nameKey.equals(ProductRepository.keyOf(name))))
      .getSingleOrNull();

  /// Adds the stock, records the bill and its items, all in one transaction.
  /// Throws [PurchaseDuplicate] for a bill that is already saved (a soft match
  /// passes only with [allowSoft]) and [PurchaseException] for bad lines.
  Future<PurchaseSaveResult> save(PurchaseInput input,
          {bool allowSoft = false}) =>
      _db.transaction(() async {
        if (input.lines.isEmpty) {
          throw PurchaseException('Tick at least one line to save');
        }
        int? supplierId;
        final g = input.supplierGstin;
        if (g != null && g.isNotEmpty) {
          supplierId = await _suppliers.ensure(g, input.supplierName);
        }

        final dup = await _duplicate(input, supplierId);
        if (dup != null && (dup.kind == DuplicateKind.exact || !allowSoft)) {
          throw PurchaseDuplicate(dup);
        }

        final seen = <String>{};
        final plans = <_Plan>[];
        for (final l in input.lines) {
          var name = l.name.trim();
          Product? p;
          if (l.productId != null) {
            p = await (_db.select(_db.products)
                  ..where((t) => t.id.equals(l.productId!)))
                .getSingleOrNull();
            if (p == null) {
              throw PurchaseException(
                  '"$name" was deleted. Please review the bill again.');
            }
          } else if (name.isNotEmpty) {
            p = await _byKey(name);
          }
          if (name.isEmpty && p != null) name = p.name;
          if (name.isEmpty) throw PurchaseException('A line has no name');
          if (l.qty <= 0) {
            throw PurchaseException('"$name": quantity must be above zero');
          }
          if (l.costPiecePaise < 0) {
            throw PurchaseException('"$name": cost cannot be negative');
          }
          final id = p != null ? 'id${p.id}' : 'new${ProductRepository.keyOf(name)}';
          if (!seen.add(id)) {
            throw PurchaseException(
                '"$name" is on the bill twice. Combine them into one line');
          }
          if (p == null) {
            final mrp = l.mrpPaise;
            if (mrp == null || mrp <= 0) {
              throw PurchaseException(
                  '"$name": type the selling price (MRP) for this new product');
            }
            if (mrp <= l.costPiecePaise) {
              throw PurchaseException('"$name": the selling price must be '
                  'more than the cost (${formatRupees(l.costPiecePaise)})');
            }
          }
          plans.add(_Plan(
              l, name, p, l.costPiecePaise * (p == null ? 1 : p.packSize)));
        }

        final result = await _stock.apply([
          for (final pl in plans)
            StockInLine(
              productId: pl.product?.id,
              name: pl.name,
              pieces: pl.line.qty,
              costPaise: pl.costUnit,
              sellPiecePaise: pl.product == null ? pl.line.mrpPaise : null,
            ),
        ]);

        final inv = input.invoiceNo?.trim();
        final billId =
            await _db.into(_db.purchaseBills).insert(PurchaseBillsCompanion.insert(
                  sumPaise: input.sumPaise,
                  supplierId: Value(supplierId),
                  invoiceNo: Value(inv == null || inv.isEmpty ? null : inv),
                  billDate: Value(input.billDate),
                  printedTotalPaise: Value(input.printedTotalPaise),
                  verified: Value(input.verified),
                  photoHash: Value(input.photoHash),
                  dedupeKey: Value(
                      dedupeKeyOf(supplierId, input.invoiceNo, input.billDate)),
                ));

        for (final pl in plans) {
          var pid = pl.product?.id;
          pid ??= (await _byKey(pl.name))?.id;
          await _db.into(_db.purchaseItems).insert(PurchaseItemsCompanion.insert(
                billId: billId,
                productName: pl.name,
                quantity: pl.line.qty,
                costPiecePaise: pl.line.costPiecePaise,
                costUnitPaise: pl.costUnit,
                productId: Value(pid),
                mrpPaise: Value(pl.line.mrpPaise),
                prevCostPaise: Value(pl.product?.costPaise),
                createdProduct: Value(pl.product == null),
              ));
        }
        return PurchaseSaveResult(billId, result.added, result.updated);
      });

  /// All saved bills, newest first, with supplier name and lines.
  Future<List<PurchaseBillView>> loadBills() async {
    final bills = await (_db.select(_db.purchaseBills)
          ..orderBy([(t) => OrderingTerm.desc(t.id)]))
        .get();
    final out = <PurchaseBillView>[];
    for (final b in bills) {
      var name = '';
      final sid = b.supplierId;
      if (sid != null) {
        final s = await (_db.select(_db.suppliers)
              ..where((t) => t.id.equals(sid)))
            .getSingleOrNull();
        name = s?.name ?? '';
      }
      final items = await (_db.select(_db.purchaseItems)
            ..where((t) => t.billId.equals(b.id))
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
      out.add(PurchaseBillView(b, name, items));
    }
    return out;
  }

  /// Takes the bill's stock back and frees its duplicate key. Refused when
  /// some of the stock has been sold since.
  Future<void> undo(int billId) => _db.transaction(() async {
        final bill = await (_db.select(_db.purchaseBills)
              ..where((t) => t.id.equals(billId)))
            .getSingleOrNull();
        if (bill == null) throw PurchaseException('Bill not found');
        if (bill.undoneAt != null) {
          throw PurchaseException('This bill was already undone');
        }
        final items = await (_db.select(_db.purchaseItems)
              ..where((t) => t.billId.equals(billId)))
            .get();

        final products = <int, Product>{};
        for (final it in items) {
          final id = it.productId;
          if (id == null) continue;
          final p = await (_db.select(_db.products)
                ..where((t) => t.id.equals(id)))
              .getSingleOrNull();
          if (p == null) continue;
          if (p.stock < it.quantity) {
            throw PurchaseException('"${it.productName}": this bill added '
                '${it.quantity} but only ${p.stock} are left. Some were sold, '
                'so the bill cannot be undone');
          }
          products[it.id] = p;
        }

        for (final it in items) {
          final p = products[it.id];
          if (p == null) continue;
          final left = p.stock - it.quantity;
          if (it.createdProduct && left == 0) {
            await (_db.delete(_db.products)..where((t) => t.id.equals(p.id)))
                .go();
            continue;
          }
          final prev = it.prevCostPaise;
          final restore = prev != null && p.costPaise == it.costUnitPaise;
          await (_db.update(_db.products)..where((t) => t.id.equals(p.id)))
              .write(ProductsCompanion(
            stock: Value(left),
            costPaise: restore ? Value(prev) : const Value.absent(),
          ));
        }

        await (_db.update(_db.purchaseBills)
              ..where((t) => t.id.equals(billId)))
            .write(PurchaseBillsCompanion(
          undoneAt: Value(DateTime.now()),
          dedupeKey: const Value(null),
        ));
      });
}
