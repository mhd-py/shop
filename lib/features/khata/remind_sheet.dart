import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/reminder.dart';
import '../../data/database.dart';
import '../../data/overdue_repository.dart';
import '../../data/settings_repository.dart';

/// Shows the editable reminder message. WhatsApp opens only when the owner
/// taps the button, and the owner presses Send there.
Future<void> showReminder(
  BuildContext context, {
  required Customer customer,
  required SettingsRepository settings,
  required OverdueRepository overdue,
}) async {
  final shop = await settings.watchShopName().first;
  if (!context.mounted) return;
  final text = reminderText(
    name: customer.name,
    shop: shop,
    amountPaise: customer.balancePaise,
  );
  final opened = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReminderSheet(customer: customer, initialText: text),
  );
  if (opened == true) await overdue.markReminded(customer.id);
}

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet({required this.customer, required this.initialText});
  final Customer customer;
  final String initialText;

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  late final _text = TextEditingController(text: widget.initialText);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final msg = _text.text.trim();
    if (msg.isEmpty) {
      setState(() => _error = 'The message is empty');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      ok = await launchUrl(
        whatsAppUri(widget.customer.phone, msg),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = 'Could not open WhatsApp. Is it installed on this phone?';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.customer;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Send reminder', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('To ${c.name}  ·  +91 ${c.phone}'),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 7,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Message',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'WhatsApp opens with this message. You press Send there. '
            'Nothing is sent automatically.',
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
              onPressed: _busy ? null : _open,
              icon: const Icon(Icons.send),
              label: const Text('Open WhatsApp'),
            ),
          ),
        ],
      ),
    );
  }
}
