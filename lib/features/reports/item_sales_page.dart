import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/database.dart';
import '../../data/product_extensions.dart';
import '../../data/report_repository.dart';

enum _Sort { quantity, sales, profit }

class ItemSalesPage extends StatefulWidget {
  const ItemSalesPage(
      {super.key,
      required this.reports,
      required this.range,
      required this.rangeText});
  final ReportRepository reports;
  final DateRange range;
  final String rangeText;

  @override
  State<ItemSalesPage> createState() => _ItemSalesPageState();
}

class _ItemSalesPageState extends State<ItemSalesPage> {
  _Sort _sort = _Sort.quantity;
  late final Future<(List<TopItem>, List<Product>)> _future = _load();

  Future<(List<TopItem>, List<Product>)> _load() async => (
        await widget.reports.itemSales(widget.range),
        await widget.reports.unsold(widget.range),
      );

  String _qty(TopItem i) => [
        if (i.pieces > 0) '${i.pieces} pcs',
        if (i.packs > 0) '${i.packs} pack${i.packs == 1 ? '' : 's'}',
      ].join(' + ');

  String _profit(TopItem i) {
    final p = i.profitPaise;
    if (p == null) return 'Profit not available';
    return 'Profit ${formatRupees(p)}${i.partialProfit ? ' (part)' : ''}';
  }

  int _key(TopItem i) => switch (_sort) {
        _Sort.quantity => i.totalPieces,
        _Sort.sales => i.salesPaise,
        _Sort.profit => i.profitPaise ?? -(1 << 50),
      };

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Items, ${widget.rangeText}'),
          bottom: const TabBar(
              tabs: [Tab(text: 'Sold'), Tab(text: 'Not sold')]),
        ),
        body: FutureBuilder<(List<TopItem>, List<Product>)>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(child: Text('Could not load items'));
            }
            final data = snap.data;
            if (data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final (sold, unsold) = data;
            return TabBarView(children: [_sold(sold), _unsold(unsold)]);
          },
        ),
      ),
    );
  }

  Widget _sold(List<TopItem> items) {
    if (items.isEmpty) {
      return const Center(child: Text('No sales in this period.'));
    }
    final sorted = [...items]..sort((a, b) => _key(b).compareTo(_key(a)));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<_Sort>(
            segments: const [
              ButtonSegment(value: _Sort.quantity, label: Text('Quantity')),
              ButtonSegment(value: _Sort.sales, label: Text('Sales')),
              ButtonSegment(value: _Sort.profit, label: Text('Profit')),
            ],
            selected: {_sort},
            onSelectionChanged: (v) => setState(() => _sort = v.first),
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, n) {
              final i = sorted[n];
              return ListTile(
                title: Text(i.name),
                subtitle: Text('${_qty(i)}. ${_profit(i)}'),
                trailing: Text(formatRupees(i.salesPaise),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _unsold(List<Product> products) {
    if (products.isEmpty) {
      return const Center(child: Text('Every product sold in this period.'));
    }
    return ListView.separated(
      itemCount: products.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, n) => ListTile(
        title: Text(products[n].name),
        subtitle: Text('Stock: ${products[n].stockText}'),
      ),
    );
  }
}
