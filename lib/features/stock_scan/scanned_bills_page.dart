import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/purchase_repository.dart';

/// Bills whose stock was added from a scan, with Undo.
class ScannedBillsPage extends StatefulWidget {
  const ScannedBillsPage({super.key, required this.purchases});
  final PurchaseRepository purchases;

  @override
  State<ScannedBillsPage> createState() => _ScannedBillsPageState();
}

class _ScannedBillsPageState extends State<ScannedBillsPage> {
  late Future<List<PurchaseBillView>> _bills = widget.purchases.loadBills();

  void _reload() {
    setState(() {
      _bills = widget.purchases.loadBills();
    });
  }

  String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _undo(PurchaseBillView v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo this bill?'),
        content: const Text('The stock it added is taken back. You can scan '
            'the same bill again afterwards.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Undo bill')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.purchases.undo(v.bill.id);
      if (mounted) _say('Bill undone');
    } on PurchaseException catch (e) {
      if (mounted) _say(e.message);
    }
    if (mounted) _reload();
  }

  Widget _tile(PurchaseBillView v) {
    final b = v.bill;
    final undone = b.undoneAt != null;
    final title = [
      v.supplierName.isEmpty ? 'Unknown supplier' : v.supplierName,
      if ((b.invoiceNo ?? '').isNotEmpty) b.invoiceNo!,
    ].join('  ·  ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        title: Text(title),
        subtitle: Text('${_date(b.createdAt)}  ·  ${v.items.length} lines  ·  '
            '${formatRupees(b.sumPaise)}'),
        trailing: undone
            ? const Chip(label: Text('Undone'))
            : (b.verified ? null : const Chip(label: Text('Unverified'))),
        children: [
          for (final it in v.items)
            ListTile(
              dense: true,
              title: Text(it.productName),
              trailing: Text('${it.quantity} × ${formatRupees(it.costPiecePaise)}'),
            ),
          if (!undone)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _undo(v),
                icon: const Icon(Icons.undo),
                label: const Text('Undo'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanned bills')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: FutureBuilder<List<PurchaseBillView>>(
            future: _bills,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = s.data ?? const <PurchaseBillView>[];
              if (list.isEmpty) {
                return const Center(child: Text('No scanned bills yet'));
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [for (final v in list) _tile(v)],
              );
            },
          ),
        ),
      ),
    );
  }
}
