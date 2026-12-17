import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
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
      if (label.isEmpty) continue;
      final fee = double.tryParse(z.fee.text.trim());
      if (fee == null || fee < 0) return toast(context, 'Enter a delivery fee for "$label"');
      list.add((label: label, fee: fee));
    }
    if (list.isEmpty) return toast(context, 'Add at least one delivery zone');
    final threshold = freeOver.text.trim().isEmpty ? null : double.tryParse(freeOver.text.trim());

    setState(() => saving = true);
    try {
      final d = await api.saveDeliverySettings(zones: list, freeShippingThreshold: threshold, preferredCourier: preferred, autoBook: autoBook);
      if (!mounted) return;
      setState(() {
        _apply(d);
        saving = false;
      });
      toast(context, 'Delivery settings saved');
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
      appBar: AppBar(title: const Text('Delivery Settings', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
      body: d == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _load, child: const Text('Retry')),
                    ]),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                if (!edit)
                  const AppCard(child: Text('Only the store owner can change these settings.', style: TextStyle(color: C.sub))),
                SectionLabel('Delivery zones', trailing: edit ? TextButton.icon(onPressed: () => setState(() => zones.add(_Zone())), icon: const Icon(Icons.add, size: 16), label: const Text('Add zone')) : null),
                AppCard(
                  child: Column(children: [
                    for (final (i, z) in zones.indexed) ...[
                      if (i > 0) const Divider(height: 16),
                      Row(children: [
                        Expanded(
                          flex: 3,
                          child: TextField(controller: z.label, enabled: edit, decoration: const InputDecoration(labelText: 'Zone', isDense: true)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: z.fee,
                            enabled: edit,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                            decoration: const InputDecoration(labelText: 'Fee', prefixText: '৳ ', isDense: true),
                          ),
                        ),
                        if (edit && zones.length > 1)
                          IconButton(
                            tooltip: 'Remove zone',
                            icon: const Icon(Icons.delete_outline, color: C.red),
                            onPressed: () => setState(() => zones.removeAt(i).dispose()),
                          ),
                      ]),
                    ],
                  ]),
                ),
                const SectionLabel('Free delivery'),
                AppCard(
                  child: TextField(
                    controller: freeOver,
                    enabled: edit,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    decoration: const InputDecoration(labelText: 'Free delivery on orders over', prefixText: '৳ ', helperText: 'Leave empty for no free delivery', isDense: true),
                  ),
                ),
                const SectionLabel('Couriers'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (final c in d.couriers)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.local_shipping_outlined, color: c.connected ? C.text : C.neutral),
                        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: c.connected ? const Pill('Connected', C.green) : const Pill('Not connected', C.neutral),
                      ),
                    const Divider(height: 1, color: C.line),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Text('Connect a courier on the website under Settings → Shipping.', style: TextStyle(fontSize: 12, color: C.sub)),
                    ),
                  ]),
                ),
                if (connected.isNotEmpty) ...[
                  const SectionLabel('Preferred courier'),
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
                        title: const Text('Book confirmed orders automatically', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        subtitle: const Text(
                          'Confirming an order sends it to the preferred courier. If booking fails, the reason is noted on the order. Unpaid online and bank-transfer orders are skipped.',
                          style: TextStyle(fontSize: 12),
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
              PrimaryButton(saving ? 'Saving…' : 'Save', icon: Icons.check, onPressed: saving ? null : _save),
            ]),
    );
  }
}
