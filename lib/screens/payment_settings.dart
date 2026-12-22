import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Which payment methods customers see at checkout. Switches save straight away.
/// Merchant accounts and keys are added on the website (Payments), never in the app.
class PaymentSettingsScreen extends StatefulWidget {
  const PaymentSettingsScreen({super.key});
  @override
  State<PaymentSettingsScreen> createState() => _PaymentSettingsScreenState();
}

class _PaymentSettingsScreenState extends State<PaymentSettingsScreen> {
  PaymentSettings? s;
  Object? error;
  String? busy; // method being switched

  static const _icons = {
    'cod': Icons.payments_outlined,
    'sslcommerz': Icons.credit_card,
    'bkash': Icons.account_balance_wallet_outlined,
    'bank_transfer': Icons.account_balance_outlined,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await api.paymentSettings();
      if (mounted) setState(() => (s = d, error = null));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _toggle(PaymentMethodSetting m, bool on) async {
    setState(() => busy = m.id);
    try {
      final d = await api.setPaymentMethod(m.id, on);
      if (!mounted) return;
      setState(() => (s = d, busy = null));
      toast(context, on ? tr('{method} switched on', {'method': m.name}) : tr('{method} switched off', {'method': m.name}));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = null);
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(on ? tr('{method} not switched on', {'method': m.name}) : tr('{method} not switched off', {'method': m.name})),
          content: Text('$e'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('OK')))],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = s;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: Text(tr('Payment Methods'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
      body: d == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
                    ]),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                if (!d.canEdit)
                  AppCard(child: Text(tr('Only the store owner can change payment methods.'), style: const TextStyle(color: C.sub))),
                SectionLabel(tr('Customers can pay with')),
                for (final m in d.methods)
                  AppCard(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(_icons[m.id] ?? Icons.payment, color: m.offered ? C.text : C.neutral)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(m.note, style: const TextStyle(fontSize: 12, color: C.sub, height: 1.35)),
                          const SizedBox(height: 8),
                          m.offered ? Pill(tr('Shown at checkout'), C.green) : Pill(tr('Hidden at checkout'), C.neutral),
                        ]),
                      ),
                      busy == m.id
                          ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                          : Switch(
                              value: m.enabled,
                              onChanged: d.canEdit && m.canToggle && busy == null ? (v) => _toggle(m, v) : null,
                            ),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: Text(
                    tr('To connect bKash, SSLCommerz or a bank account, add the details on the website under Payments. '
                        'If every method is off, customers can still pay cash on delivery.'),
                    style: const TextStyle(fontSize: 12, color: C.sub, height: 1.4),
                  ),
                ),
              ]),
            ),
    );
  }
}
