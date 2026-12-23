import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Delivery zones and fees, free delivery, preferred courier and automatic booking.
/// Courier accounts themselves are connected on the website (Settings → Shipping).
class DeliverySettingsScreen extends StatefulWidget {
  const DeliverySettingsScreen({super.key});
  @override
  State<DeliverySettingsScreen> createState() => _DeliverySettingsScreenState();
}

class _Zone {
  final label = TextEditingController();
  final fee = TextEditingController();
  _Zone([String l = '', double? f]) {
    label.text = l;
    fee.text = f == null ? '' : _num(f);
  }
  void dispose() {
    label.dispose();
    fee.dispose();
  }
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

class _DeliverySettingsScreenState extends State<DeliverySettingsScreen> {
  DeliverySettings? s;
  Object? error;
  bool saving = false;
  final zones = <_Zone>[];
  final freeOver = TextEditingController();
  String? preferred;
  bool autoBook = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final z in zones) {
      z.dispose();
    }
    freeOver.dispose();
    super.dispose();
  }

  void _apply(DeliverySettings d) {
    for (final z in zones) {
      z.dispose();
    }
    zones
      ..clear()
      ..addAll([for (final z in d.zones) _Zone(z.label, z.fee)]);
    freeOver.text = d.freeShippingThreshold == null ? '' : _num(d.freeShippingThreshold!);
    preferred = d.preferredCourier;
    autoBook = d.autoBook;
    s = d;
    error = null;
  }

  Future<void> _load() async {
    try {
      final d = await api.deliverySettings();
      if (mounted) setState(() => _apply(d));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _save() async {
    final list = <({String label, double fee})>[];
    for (final z in zones) {
      final label = z.label.text.trim();
      if (label.isEmpty) {
        if (z.fee.text.trim().isEmpty) continue;
        return toast(context, tr('Enter a name for every delivery zone'));
      }
      final fee = double.tryParse(z.fee.text.trim());
      if (fee == null || fee < 0) return toast(context, tr('Enter a delivery fee for "{zone}"', {'zone': label}));
      list.add((label: label, fee: fee));
    }
    if (list.isEmpty) return toast(context, tr('Add at least one delivery zone'));
    final threshold = freeOver.text.trim().isEmpty ? null : double.tryParse(freeOver.text.trim());
    // Saving "no amount" for a mistyped one would switch free delivery off without a word.
    if (freeOver.text.trim().isNotEmpty && (threshold == null || threshold < 0)) return toast(context, tr('Enter a valid free delivery amount'));

    setState(() => saving = true);
    try {
      final d = await api.saveDeliverySettings(zones: list, freeShippingThreshold: threshold, preferredCourier: preferred, autoBook: autoBook);
      if (!mounted) return;
      setState(() {
        _apply(d);
        saving = false;
      });
      toast(context, tr('Delivery settings saved'));
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = s;
    final edit = d?.canEdit ?? false;
    final connected = d?.couriers.where((c) => c.connected).toList() ?? [];
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: Text(tr('Delivery Settings'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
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
                if (!edit)
                  AppCard(child: Text(tr('Only the store owner can change these settings.'), style: const TextStyle(color: C.sub))),
                SectionLabel(tr('Delivery zones'), trailing: edit ? TextButton.icon(onPressed: () => setState(() => zones.add(_Zone())), icon: const Icon(Icons.add, size: 16), label: Text(tr('Add zone'))) : null),
                AppCard(
                  child: Column(children: [
                    for (final (i, z) in zones.indexed) ...[
                      if (i > 0) const Divider(height: 16),
                      Row(children: [
                        Expanded(
                          flex: 3,
                          child: TextField(controller: z.label, enabled: edit, decoration: InputDecoration(labelText: tr('Zone'), isDense: true)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: z.fee,
                            enabled: edit,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                            decoration: InputDecoration(labelText: tr('Fee'), prefixText: '৳ ', isDense: true),
                          ),
                        ),
                        if (edit && zones.length > 1)
                          IconButton(
                            tooltip: tr('Remove zone'),
                            icon: const Icon(Icons.delete_outline, color: C.red),
                            onPressed: () => setState(() => zones.removeAt(i).dispose()),
                          ),
                      ]),
                    ],
                  ]),
                ),
                SectionLabel(tr('Free delivery')),
                AppCard(
                  child: TextField(
                    controller: freeOver,
                    enabled: edit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    decoration: InputDecoration(labelText: tr('Free delivery on orders over'), prefixText: '৳ ', helperText: tr('Leave empty for no free delivery'), isDense: true),
                  ),
                ),
                SectionLabel(tr('Couriers')),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (final c in d.couriers)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.local_shipping_outlined, color: c.connected ? C.text : C.neutral),
                        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: c.connected ? Pill(tr('Connected'), C.green) : Pill(tr('Not connected'), C.neutral),
                      ),
                    const Divider(height: 1, color: C.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Text(tr('Connect a courier on the website under Settings → Shipping.'), style: const TextStyle(fontSize: 12, color: C.sub)),
                    ),
                  ]),
                ),
                if (connected.isNotEmpty) ...[
                  SectionLabel(tr('Preferred courier')),
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final c in connected)
                          ChoiceChip(label: Text(c.name), selected: preferred == c.id, onSelected: edit ? (_) => setState(() => preferred = c.id) : null),
                      ]),
                      const Divider(height: 24),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: autoBook,
                        onChanged: edit ? (v) => setState(() => autoBook = v) : null,
                        title: Text(tr('Book confirmed orders automatically'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        subtitle: Text(
                          tr('Confirming an order sends it to the preferred courier. If booking fails, the reason is noted on the order. Unpaid online and bank-transfer orders are skipped.'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ]),
                  ),
                ],
              ]),
            ),
      bottomNavigationBar: d == null || !edit
          ? null
          : BottomAction(children: [
              PrimaryButton(saving ? tr('Saving…') : tr('Save'), icon: Icons.check, onPressed: saving ? null : _save),
            ]),
    );
  }
}
