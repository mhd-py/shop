import 'package:material_ui/material_ui.dart';

import '../../data/product_extensions.dart';
import '../../data/report_repository.dart';
import '../../data/settings_repository.dart';

class ReorderPage extends StatefulWidget {
  const ReorderPage(
      {super.key, required this.reports, required this.settings});
  final ReportRepository reports;
  final SettingsRepository settings;

  @override
  State<ReorderPage> createState() => _ReorderPageState();
}

class _ReorderPageState extends State<ReorderPage> {
  late final Future<List<ReorderItem>> _future = _load();

  Future<List<ReorderItem>> _load() async {
    final threshold = await widget.settings.watchLowStockThreshold().first;
    return widget.reports.reorderList(DateTime.now(), threshold);
  }

  String _detail(ReorderItem i) {
    final left = i.daysLeft;
    final stock = 'Stock: ${i.product.stockText}';
    if (left == null) return '$stock. No sales in ${i.days} days.';
    return '$stock. Sold ${i.soldPieces} pcs in ${i.days} '
        'day${i.days == 1 ? '' : 's'}.';
  }

  String _badge(ReorderItem i) {
    if (i.product.stock <= 0) return 'Out of stock';
    final left = i.daysLeft;
    if (left == null) return 'Low stock';
    if (left < 1) return 'Under 1 day';
    return '$left day${left == 1 ? '' : 's'} left';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reorder list')),
      body: FutureBuilder<List<ReorderItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load the list'));
          }
          final items = snap.data;
          if (items == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (items.isEmpty) {
            return const Center(child: Text('Nothing to reorder now.'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, n) {
              final i = items[n];
              return ListTile(
                title: Text(i.product.name),
                subtitle: Text(_detail(i)),
                trailing: Text(_badge(i),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              );
            },
          );
        },
      ),
    );
  }
}
