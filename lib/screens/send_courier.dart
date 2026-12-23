import 'package:flutter/material.dart';
import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';

/// Book the order's parcel with Steadfast, Pathao or RedX. Pops `true` when booked.
class SendCourierScreen extends StatefulWidget {
  final int orderId;
  final String orderNumber;
  const SendCourierScreen(this.orderId, this.orderNumber, {super.key});
  @override
  State<SendCourierScreen> createState() => _SendCourierScreenState();
}

class _SendCourierScreenState extends State<SendCourierScreen> {
  CourierOptions? opts;
  Object? error;
  bool listFailed = false;
  String provider = '';
  bool sending = false;
  final weight = TextEditingController();
  final note = TextEditingController();

  // Pathao
  List<Place> cities = [], zones = [];
  int? cityId, zoneId;
  // RedX
  List<Place> redxAreas = [];
  Place? redxArea;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    weight.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await api.courierOptions(widget.orderId);
      if (!mounted) return;
      setState(() {
        opts = o;
        error = null;
        provider = o.couriers.any((c) => c.id == o.preferred) ? o.preferred! : (o.couriers.isEmpty ? '' : o.couriers.first.id);
        weight.text = o.weight > 0 ? o.weight.toStringAsFixed(1) : '';
        redxArea = o.redxArea;
        cityId = o.pathaoCityId;
        zoneId = o.pathaoZoneId;
      });
      _loadProviderData();
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _loadProviderData() async {
    if (listFailed) setState(() => listFailed = false);
    try {
      if (provider == 'pathao' && cities.isEmpty) {
        final c = await api.courierLocations('pathao', 'city');
        if (!mounted) return;
        setState(() => cities = c);
        if (cityId != null) await _loadZones(keepZone: true);
      }
      if (provider == 'redx' && redxAreas.isEmpty) {
        final a = await api.courierLocations('redx', 'area');
        if (!mounted) return;
        setState(() => redxAreas = a);
      }
    } catch (_) {
      // Pathao reads the address itself, so booking still works; RedX needs an area and offers a retry.
      if (mounted) setState(() => listFailed = true);
    }
  }

  Future<void> _loadZones({bool keepZone = false}) async {
    if (cityId == null) return setState(() => (zones = [], zoneId = null));
    final city = cityId;
    List<Place> z = [];
    try {
      z = await api.courierLocations('pathao', 'zone', parent: city);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (!mounted || city != cityId) return;
    setState(() {
      zones = z;
      if (!keepZone || !z.any((e) => e.id == zoneId)) zoneId = null;
    });
  }

  Future<void> _pickRedxArea() async {
    final picked = await showModalBottomSheet<Place>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => _AreaPicker(redxAreas),
    );
    if (picked != null) setState(() => redxArea = picked);
  }

  Future<void> _send() async {
    if (provider == 'redx' && redxArea == null) {
      toast(context, tr('Choose the RedX delivery area'));
      return;
    }
    final kg = double.tryParse(weight.text.trim());
    if (weight.text.trim().isNotEmpty && (kg == null || kg < 0.1 || kg > 50)) {
      toast(context, tr('Enter a weight between 0.1 and 50 kg'));
      return;
    }
    setState(() => sending = true);
    try {
      final message = await api.sendToCourier(
        widget.orderId,
        provider,
        weight: kg,
        note: note.text.trim(),
        city: provider == 'pathao' ? cityId : null,
        zone: provider == 'pathao' ? zoneId : null,
        redxArea: provider == 'redx' ? redxArea : null,
      );
      if (!mounted) return;
      toast(context, message);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => sending = false);
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(tr('Not booked')),
          content: Text('$e'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('OK')))],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = opts;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: Text(tr('Send #{number} to courier', {'number': widget.orderNumber}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
      body: o == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                      const SizedBox(height: 8),
                      OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
                    ]),
            )
          : o.couriers.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      tr('No courier is set up for this store.\nAdd Steadfast, Pathao or RedX on the website under Settings → Shipping.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: C.sub, height: 1.5),
                    ),
                  ),
                )
              : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                  SectionLabel(tr('Deliver to')),
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.address.isEmpty ? tr('No address on the order') : o.address, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(o.phone, style: mono(13, C.sub, FontWeight.w600)),
                      const Divider(height: 20),
                      KeyValue(tr('Cash to collect'), o.codAmount == 0 ? tr('৳0 (paid online)') : '৳${n(o.codAmount.toStringAsFixed(0))}'),
                    ]),
                  ),
                  SectionLabel(tr('Courier')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in o.couriers)
                      ChoiceChip(
                        label: Text(c.name),
                        selected: provider == c.id,
                        onSelected: (_) {
                          setState(() => provider = c.id);
                          _loadProviderData();
                        },
                      ),
                  ]),
                  if (provider == 'pathao') ...[
                    SectionLabel(tr('Delivery area')),
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (o.pathaoPlace.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(tr('Pathao suggests: {place}', {'place': o.pathaoPlace}), style: const TextStyle(fontSize: 12, color: C.sub)),
                          ),
                        DropdownButtonFormField<int?>(
                          // Keyed so a new suggestion or list rebuilds the field with it.
                          key: ValueKey('city-$cityId-${cities.length}'),
                          initialValue: cities.any((c) => c.id == cityId) ? cityId : null,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: tr('City')),
                          items: [
                            DropdownMenuItem(value: null, child: Text(tr('Auto (from address)'))),
                            for (final c in cities) DropdownMenuItem(value: c.id, child: Text(c.name)),
                          ],
                          onChanged: (v) {
                            setState(() => cityId = v);
                            _loadZones();
                          },
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int?>(
                          key: ValueKey('zone-$cityId-$zoneId-${zones.length}'),
                          initialValue: zones.any((z) => z.id == zoneId) ? zoneId : null,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: tr('Zone')),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('—')),
                            for (final z in zones) DropdownMenuItem(value: z.id, child: Text(z.name)),
                          ],
                          onChanged: cityId == null ? null : (v) => setState(() => zoneId = v),
                        ),
                      ]),
                    ),
                  ],
                  if (provider == 'redx') ...[
                    SectionLabel(tr('Delivery area')),
                    AppCard(
                      child: InkWell(
                        onTap: redxAreas.isNotEmpty ? _pickRedxArea : (listFailed ? _loadProviderData : null),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                              redxArea == null ? tr(redxAreas.isNotEmpty ? 'Choose area' : (listFailed ? 'Could not load the areas. Tap to retry.' : 'Loading RedX areas…')) : redxArea!.name,
                              style: TextStyle(fontWeight: FontWeight.w600, color: redxArea == null ? C.sub : C.text),
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: C.neutral),
                        ]),
                      ),
                    ),
                  ],
                  SectionLabel(tr('Parcel')),
                  AppCard(
                    child: Column(children: [
                      TextField(
                        controller: weight,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: tr('Weight (kg)')),
                      ),
                      TextField(
                        controller: note,
                        maxLength: 250,
                        decoration: InputDecoration(labelText: tr('Note for the rider (optional)'), counterText: ''),
                      ),
                    ]),
                  ),
                ]),
      bottomNavigationBar: o == null || o.couriers.isEmpty
          ? null
          : BottomAction(children: [
              PrimaryButton(tr(sending ? 'Booking…' : 'Book parcel'), icon: Icons.local_shipping_outlined, onPressed: sending ? null : _send),
            ]),
    );
  }
}

class _AreaPicker extends StatefulWidget {
  final List<Place> areas;
  const _AreaPicker(this.areas);
  @override
  State<_AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<_AreaPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final query = q.toLowerCase();
    final list = (query.isEmpty
            ? widget.areas
            : widget.areas.where((a) => '${a.name} ${a.district} ${a.postCode}'.toLowerCase().contains(query)))
        .take(80)
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Search area, district or post code')),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                title: Text(list[i].name),
                subtitle: Text([list[i].district, list[i].postCode].where((s) => s.isNotEmpty).join(' · ')),
                onTap: () => Navigator.pop(context, list[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
