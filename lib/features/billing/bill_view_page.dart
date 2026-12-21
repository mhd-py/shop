import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/bill_repository.dart';
import '../../data/database.dart';
import '../../data/tables/bill_items.dart';
import '../../data/tables/bills.dart';

/// Read-only view of a saved bill.
class BillViewPage extends StatelessWidget {
  const BillViewPage({super.key, required this.bills, required this.billId});
  final BillRepository bills;
  final int billId;

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour < 12 ? 'AM' : 'PM';
    return '${two(d.day)}/${two(d.month)}/${d.year} $h:${two(d.minute)} $ap';
  }

  Widget _row(BuildContext context, String label, String value,
      {bool big = false}) {
    final t = Theme.of(context).textTheme;
    final style = big
        ? t.titleLarge?.copyWith(fontWeight: FontWeight.w700)
        : t.titleMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ]),
    );
  }

  Widget _items(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<List<BillItem>>(
      stream: bills.watchItems(billId),
      builder: (context, snap) {
        final items = snap.data ?? const <BillItem>[];
        if (items.isEmpty) return const SizedBox.shrink();
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              for (final i in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(i.productName,
                                style: theme.textTheme.titleMedium),
                            Text(
                              '${i.quantity} ${i.unit == SaleUnit.pack ? 'pack' : 'pc'}'
                              ' × ${formatRupees(i.unitPricePaise)}'
                              '${i.returnedQty > 0 ? '  ·  ${i.returnedQty} returned' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Text(formatRupees(i.lineTotalPaise),
                          style: theme.textTheme.titleMedium),
                    ],
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, Bill b) {
    final theme = Theme.of(context);
    final rows = <Widget>[
      if (b.discountPaise > 0) ...[
        _row(context, 'Subtotal', formatRupees(b.totalPaise + b.discountPaise)),
        _row(context, 'Discount', '- ${formatRupees(b.discountPaise)}'),
      ],
      _row(context, 'Total', formatRupees(b.totalPaise)),
      if (b.returnedPaise > 0)
        _row(context, 'Returned', '- ${formatRupees(b.returnedPaise)}'),
    ];
    switch (b.paymentMethod) {
      case PaymentMethod.cash:
        rows
          ..add(_row(context, 'Paid by', 'Cash'))
          ..add(_row(context, 'Received', formatRupees(b.receivedPaise ?? 0)))
          ..add(_row(context, 'Change returned',
              formatRupees(b.changePaise ?? 0)));
      case PaymentMethod.split:
        rows
          ..add(_row(context, 'Paid by', 'Split'))
          ..add(_row(context, 'Cash', formatRupees(b.cashPaise)))
          ..add(_row(context, 'UPI', formatRupees(b.upiPaise)));
      case PaymentMethod.upi:
        rows.add(_row(context, 'Paid by', 'UPI'));
      case PaymentMethod.khata:
        rows
          ..add(_row(context, 'Customer', b.customerName ?? ''))
          ..addAll([
            if (b.cashPaise > 0)
              _row(context, 'Paid now (Cash)', formatRupees(b.cashPaise)),
            if (b.upiPaise > 0)
              _row(context, 'Paid now (UPI)', formatRupees(b.upiPaise)),
          ])
          ..add(_row(context, 'Added to Khata',
              formatRupees(b.totalPaise - b.cashPaise - b.upiPaise)));
    }
    return ListView(children: [
      Center(
          child: Text('Bill ${b.billNumber}',
              style: theme.textTheme.headlineSmall)),
      Center(child: Text(_date(b.createdAt))),
      if (b.cancelledAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Center(
            child: Text('Cancelled on ${_date(b.cancelledAt!)}',
                style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600)),
          ),
        ),
      const SizedBox(height: 16),
      _items(context),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: rows),
        ),
      ),
    ]);
  }

  Widget _gone(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'This bill was cleared from the app, so its details are no longer available.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bill')),
      body: StreamBuilder<Bill?>(
        stream: bills.watchBill(billId),
        builder: (context, snap) {
          if (!snap.hasData && snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final b = snap.data;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: b == null ? _gone(context) : _body(context, b),
              ),
            ),
          );
        },
      ),
    );
  }
}
