import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/money.dart';
import '../../core/upi.dart';
import '../../data/settings_repository.dart';

Widget _panelRow(BuildContext context, String label, String value,
    {bool big = false}) {
  final style = big
      ? Theme.of(context)
          .textTheme
          .titleLarge
          ?.copyWith(fontWeight: FontWeight.w700)
      : Theme.of(context).textTheme.titleMedium;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ],
    ),
  );
}

/// Cash received field, quick chips and the change to return.
/// The parent owns [controller] and reads the received amount from it.
class CashPanel extends StatelessWidget {
  const CashPanel({
    super.key,
    required this.controller,
    required this.totalPaise,
    required this.onChanged,
    this.autofocus = true,
  });
  final TextEditingController controller;
  final int totalPaise;
  final VoidCallback onChanged;
  final bool autofocus;

  static const _quick = [5000, 10000, 20000, 50000];

  @override
  Widget build(BuildContext context) {
    final received = parseRupees(controller.text) ?? 0;
    final change = received - totalPaise;
    final quick = _quick.where((q) => q >= totalPaise).toList();
    final empty = controller.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: const InputDecoration(
            labelText: 'Cash received',
            prefixText: '₹ ',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('Exact'),
              onPressed: () {
                controller.text = (totalPaise / 100).toStringAsFixed(2);
                onChanged();
              },
            ),
            for (final q in quick)
              ActionChip(
                label: Text('₹${q ~/ 100}'),
                onPressed: () {
                  controller.text = '${q ~/ 100}';
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: received < totalPaise
                ? _panelRow(context, empty ? 'Change' : 'Still needed',
                    empty ? '—' : formatRupees(totalPaise - received),
                    big: true)
                : _panelRow(context, 'Change to return', formatRupees(change),
                    big: true),
          ),
        ),
      ],
    );
  }
}

/// UPI QR for [totalPaise], using the UPI ID and shop name from Settings.
class UpiPanel extends StatefulWidget {
  const UpiPanel({super.key, required this.settings, required this.totalPaise});
  final SettingsRepository settings;
  final int totalPaise;

  @override
  State<UpiPanel> createState() => _UpiPanelState();
}

class _UpiPanelState extends State<UpiPanel> {
  late final Stream<String> _upiId = widget.settings.watchUpiId();
  late final Stream<String> _shopName = widget.settings.watchShopName();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<String>(
      stream: _upiId,
      initialData: '',
      builder: (context, upiSnap) {
        final upi = upiSnap.data ?? '';
        if (validateUpiId(upi) != null) {
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No UPI ID is set. Open the Settings tab, add your UPI ID, '
                'then come back to show the QR code.\n\n'
                'If the customer has already paid some other way, you can '
                'still tap "Payment received".',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          );
        }
        return StreamBuilder<String>(
          stream: _shopName,
          initialData: '',
          builder: (context, nameSnap) {
            final uri = buildUpiUri(
                upiId: upi,
                name: nameSnap.data ?? '',
                amountPaise: widget.totalPaise);
            return Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Ask the customer to scan and pay',
                        style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    QrImageView(
                      data: uri,
                      size: 220,
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 8),
                    Text(formatRupees(widget.totalPaise),
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(upi, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
