import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import '../../core/money.dart';
import '../../core/reminder.dart';
import '../../core/share_pdf.dart';
import '../../core/statement_pdf.dart';
import '../../data/database.dart';
import '../../data/overdue_repository.dart';
import '../../data/settings_repository.dart';
import '../../data/statement_repository.dart';

/// Preview sheet for the statement PDF. Nothing is sent automatically: the
/// owner picks the chat in the share sheet and presses Send there.
Future<void> showStatementSheet(
  BuildContext context, {
  required Customer customer,
  required StatementRepository statements,
  required SettingsRepository settings,
  required OverdueRepository overdue,
}) async {
  final statement = await statements.build(customer.id);
  final shop = await settings.watchShopName().first;
  final upi = await settings.watchUpiId().first;
  if (statement == null || !context.mounted) return;
  final text = reminderText(
    name: customer.name,
    shop: shop,
    amountPaise: statement.balancePaise,
  );
  final shared = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _StatementSheet(
      statement: statement,
      shop: shop,
      upiId: upi,
      initialText: text,
    ),
  );
  if (shared == true) await overdue.markReminded(customer.id);
}

class _StatementSheet extends StatefulWidget {
  const _StatementSheet({
    required this.statement,
    required this.shop,
    required this.upiId,
    required this.initialText,
  });
  final PendingStatement statement;
  final String shop;
  final String upiId;
  final String initialText;

  @override
  State<_StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<_StatementSheet> {
  late final _text = TextEditingController(text: widget.initialText);
  late bool _qr = widget.upiId.trim().isNotEmpty;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final msg = _text.text.trim();
    if (msg.isEmpty) {
      setState(() => _error = 'The message is empty');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = widget.statement;
      final bytes = await buildStatementPdf(
        s,
        regularFont: await rootBundle.load('assets/fonts/statement-regular.ttf'),
        boldFont: await rootBundle.load('assets/fonts/statement-bold.ttf'),
        message: msg,
        shopName: widget.shop,
        upiId: widget.upiId,
        includeQr: _qr,
      );
      final status = await sharePdf(
        statementFileName(s.customerName, s.generatedAt),
        bytes,
        text: msg,
      );
      if (!mounted) return;
      if (status == ShareResultStatus.unavailable) {
        setState(() {
          _busy = false;
          _error = 'Sharing is not available here. Try it on the phone.';
        });
      } else if (status == ShareResultStatus.dismissed) {
        setState(() => _busy = false);
      } else {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not create the PDF. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.statement;
    final hasUpi = widget.upiId.trim().isNotEmpty;
    final n = s.lines.length;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Statement PDF', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('${s.customerName}  ·  +91 ${s.phone}'),
          const SizedBox(height: 4),
          Text(
            '$n pending ${n == 1 ? 'bill' : 'bills'}  ·  '
            'Total ${formatRupees(s.balancePaise)}',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Message (also printed on the PDF)',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include UPI QR'),
            subtitle: hasUpi ? null : const Text('Add your UPI ID in Settings'),
            value: _qr,
            onChanged: hasUpi ? (v) => setState(() => _qr = v) : null,
          ),
          Text(
            'The share sheet opens. Pick the customer\'s chat and press '
            'Send. Nothing is sent automatically.',
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.share),
              label: const Text('Share PDF'),
            ),
          ),
        ],
      ),
    );
  }
}
