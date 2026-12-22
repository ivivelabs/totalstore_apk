import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'contact.dart';
import 'i18n.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Calls the customer about [order]. When the user is back in the app after the call, asks how it went and saves
/// that to the order's history (shown in the app's timeline and the web dashboard's Activity). Returns the saved
/// call, or null when skipped.
Future<CallLog?> callAndLog(BuildContext context, OrderDetail order) async {
  final phone = order.customerPhone;
  if (phone.replaceAll(RegExp(r'[^\d+]'), '').isEmpty) {
    toast(context, tr('This customer has no phone number.'));
    return null;
  }
  final back = _BackInApp();
  await callPhone(context, phone);
  await back.wait();
  if (!context.mounted) return null;
  return logCallSheet(context, order);
}

/// Asks how a call went (also for a call made from another phone) and saves it to the order's history.
Future<CallLog?> logCallSheet(BuildContext context, OrderDetail order) async {
  final saved = await showModalBottomSheet<CallLog>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (_) => _CallOutcomeSheet(order),
  );
  if (saved != null && context.mounted) toast(context, tr('Call saved to the order history'));
  return saved;
}

/// Completes once the app is in front again after the dialer took over. If the app never leaves the screen within
/// a few seconds (no dialer, a desktop or an emulator), it completes then, so the call can still be noted.
class _BackInApp with WidgetsBindingObserver {
  final _done = Completer<void>();
  bool _left = false;
  Timer? _fallback;

  _BackInApp() {
    WidgetsBinding.instance.addObserver(this);
    _fallback = Timer(const Duration(seconds: 4), () {
      if (!_left) _finish();
    });
  }

  Future<void> wait() => _done.future;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_left) _finish();
    } else {
      _left = true;
    }
  }

  void _finish() {
    _fallback?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (!_done.isCompleted) _done.complete();
  }
}

class _CallOutcomeSheet extends StatefulWidget {
  final OrderDetail order;
  const _CallOutcomeSheet(this.order);
  @override
  State<_CallOutcomeSheet> createState() => _CallOutcomeSheetState();
}

class _CallOutcomeSheetState extends State<_CallOutcomeSheet> {
  final note = TextEditingController();
  String? outcome;
  bool busy = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final call = await api.logCall(widget.order.id, outcome!, note: note.text.trim(), phone: widget.order.customerPhone);
      if (mounted) Navigator.pop(context, call);
    } catch (e) {
      if (mounted) {
        toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('How did the call go?'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${widget.order.customerName} · ${widget.order.customerPhone}', style: mono(12, C.sub)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (key, label) in widget.order.callOutcomes)
              ChoiceChip(label: Text(tr(label)), selected: outcome == key, onSelected: busy ? null : (_) => setState(() => outcome = key)),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: note,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('Note (optional)'), hintText: tr('e.g. deliver after 5pm, call back tomorrow')),
          ),
          const SizedBox(height: 8),
          Row(children: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(tr('Skip'))),
            const Spacer(),
            FilledButton.icon(
              onPressed: outcome == null || busy ? null : save,
              icon: const Icon(Icons.check),
              label: Text(busy ? tr('Saving...') : tr('Save')),
            ),
          ]),
        ]),
      );
}

/// The order's calls, newest first, for the order screens.
class CallHistory extends StatelessWidget {
  final List<CallLog> calls;
  const CallHistory(this.calls, {super.key});

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(children: [
          for (var i = 0; i < calls.length; i++) ...[
            if (i > 0) const Divider(height: 18, color: C.line),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(calls[i].reached ? Icons.call : Icons.phone_missed, size: 18, color: calls[i].reached ? C.green : C.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(calls[i].label), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (calls[i].note.isNotEmpty) Text(calls[i].note, style: const TextStyle(fontSize: 13)),
                  Text([_when(calls[i].at), if (calls[i].calledBy.isNotEmpty) calls[i].calledBy].join(' · '), style: const TextStyle(fontSize: 11, color: C.sub)),
                ]),
              ),
            ]),
          ],
        ]),
      );

  static String _when(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${n(t.day)}/${n(t.month)} ${n(two(h))}:${n(two(t.minute))} ${t.hour < 12 ? 'AM' : 'PM'}';
  }
}
