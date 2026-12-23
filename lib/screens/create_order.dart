import 'dart:math';
import 'package:flutter/material.dart';
import '../api.dart';
import '../models.dart';
import '../pay_badge.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';
import 'catalog.dart';
import '../notifier.dart';
import 'order_confirmation.dart';

/// The keys the backend uses for its standard zones, whose names it sends in the app's language.
/// A store's own zones are sent by their name.
String zoneKey(String label) => switch (label) {
      'Inside Dhaka' || 'ঢাকার ভিতরে' => 'inside_dhaka',
      'Sub-Dhaka' || 'ঢাকার উপকণ্ঠ' => 'sub_dhaka',
      'Outside Dhaka' || 'ঢাকার বাইরে' => 'outside_dhaka',
      _ => label,
    };

/// The delivery fee for an order of [subtotal]: free from the store's free-delivery amount up, like its checkout.
double deliveryFee(double zoneFee, double subtotal, double? freeFrom) => freeFrom != null && freeFrom > 0 && subtotal >= freeFrom ? 0 : zoneFee;

class CreateOrderScreen extends StatefulWidget {
  final CustomerItem? customer;
  final ProductItem? product;
  const CreateOrderScreen({super.key, this.customer, this.product});
  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  int step = 0;
  CustomerItem? buyer;
  String notes = '';
  final cart = <CartLine>[];
  int zone = 0;
  bool prepaid = false, busy = false;

  /// Identifies this order when it is sent again after a timeout.
  final attempt = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';

  /// The store's delivery zones and whether it takes bKash; null until loaded.
  DeliverySettings? delivery;
  bool bkash = false;
  Object? optionsError;

  Future<void> loadOptions() async {
    if (optionsError != null) setState(() => optionsError = null);
    try {
      final r = await Future.wait([api.deliverySettings(), api.paymentSettings()]);
      if (!mounted) return;
      setState(() {
        delivery = r[0] as DeliverySettings;
        bkash = (r[1] as PaymentSettings).methods.any((m) => m.id == 'bkash' && m.offered);
      });
    } catch (e) {
      if (mounted) setState(() => optionsError = e);
    }
  }

  @override
  void initState() {
    super.initState();
    loadOptions();
    buyer = widget.customer;
    if (widget.product != null) cart.add(CartLine(widget.product!, 1));
  }

  double get subtotal => cart.fold(0, (a, l) => a + l.total);
  double get fee {
    final d = delivery;
    return d == null || d.zones.isEmpty ? 0 : deliveryFee(d.zones[zone].fee, subtotal, d.freeShippingThreshold);
  }

  Future<void> submit() async {
    final b = buyer!;
    setState(() => busy = true);
    try {
      final o = await api.createOrder(
        customer: {
          if (b.id != null) 'id': b.id,
          'name': b.name,
          'phone': b.phone,
          'address': b.address,
          'city': b.city,
        },
        lines: cart,
        shippingFee: fee,
        zone: zoneKey(delivery!.zones[zone].label),
        bkash: prepaid,
        attempt: attempt,
        notes: notes,
      );
      notifier.markSeen(o.id);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderConfirmationScreen(o)));
    } catch (e) {
      if (mounted) {
        toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  Future<void> editNote() async {
    final c = TextEditingController(text: notes);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Fulfillment note')),
        content: TextField(controller: c, maxLines: 3, decoration: InputDecoration(hintText: tr('Packaging instructions or promo tag'))),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))), TextButton(onPressed: () => Navigator.pop(d, c.text), child: Text(tr('Save')))],
      ),
    );
    if (v != null) setState(() => notes = v.trim());
  }

  @override
  Widget build(BuildContext context) {
    final count = const [1, 2, 4][step];
    // Back goes to the previous step, so the order isn't lost by accident.
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) setState(() => step--);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Column(children: [
          Text('${(api.store?.name ?? '').toUpperCase()} • ${tr('NEW ORDER')}', style: const TextStyle(fontSize: 9, color: C.sub, letterSpacing: .5)),
          Text(tr('Create Order'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ]),
        centerTitle: true,
        actions: [Padding(padding: const EdgeInsets.only(right: 16), child: Center(child: Tag(tr('{n} of 4', {'n': count}))))],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Container(
                  height: 3,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(color: i < count ? C.primary : C.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
          ]),
        ),
        Expanded(
          child: switch (step) {
            0 => _CustomerStep(selected: buyer, onSelect: (c) => setState(() => buyer = c), onEditNote: editNote, notes: notes),
            1 => _ProductStep(cart: cart, notes: notes, onChanged: () => setState(() {}), onEditNote: editNote),
            _ => _ReviewStep(
                buyer: buyer!,
                cart: cart,
                delivery: delivery,
                error: optionsError,
                onRetry: loadOptions,
                fee: fee,
                zone: zone,
                bkash: bkash,
                prepaid: prepaid,
                onZone: (v) => setState(() => zone = v),
                onPrepaid: (v) => setState(() => prepaid = v),
                onEditBuyer: () => setState(() => step = 0),
              ),
          },
        ),
      ]),
      bottomNavigationBar: BottomAction(children: [
        if (step == 0)
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Selected Buyer'), style: const TextStyle(fontSize: 10, color: C.sub)),
                Text(buyer?.name ?? tr('None yet'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ]),
            ),
            SizedBox(width: 240, child: PrimaryButton(tr('Continue to Products'), icon: Icons.arrow_forward, trailingIcon: true, onPressed: buyer == null ? null : () => setState(() => step = 1))),
          ])
        else if (step == 1) ...[
          PrimaryButton(tr('Continue to Delivery ({amount})', {'amount': money(subtotal)}), icon: Icons.arrow_forward, trailingIcon: true, onPressed: cart.isEmpty ? null : () => setState(() => step = 2)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Step 2/4'), style: const TextStyle(fontSize: 10, color: C.sub))),
        ] else ...[
          PrimaryButton(busy ? tr('Creating...') : tr('Create Order ({amount})', {'amount': money(subtotal + fee)}), icon: Icons.check_circle_outline, onPressed: busy || (delivery?.zones.isEmpty ?? true) ? null : submit),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'), style: const TextStyle(color: C.sub))),
        ],
        if (step > 0)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: busy ? null : () => setState(() => step--), icon: const Icon(Icons.arrow_back, size: 14), label: Text(tr('Back')))),
      ]),
      ),
    );
  }
}

class _CustomerStep extends StatefulWidget {
  final CustomerItem? selected;
  final ValueChanged<CustomerItem> onSelect;
  final VoidCallback onEditNote;
  final String notes;
  const _CustomerStep({required this.selected, required this.onSelect, required this.onEditNote, required this.notes});
  @override
  State<_CustomerStep> createState() => _CustomerStepState();
}

class _CustomerStepState extends State<_CustomerStep> {
  late Future<Paged<CustomerItem>> future = api.customers();

  Future<void> createNew() async {
    final name = TextEditingController(), phone = TextEditingController(), address = TextEditingController(), city = TextEditingController(text: 'Dhaka');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('New customer')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: tr('Full name'))),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Phone'))),
            TextField(controller: address, decoration: InputDecoration(labelText: tr('Delivery address'))),
            TextField(controller: city, decoration: InputDecoration(labelText: tr('City'))),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))), TextButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Use customer')))],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && phone.text.trim().isNotEmpty) {
      widget.onSelect(CustomerItem({'name': name.text.trim(), 'phone': phone.text.trim(), 'address': address.text.trim(), 'city': city.text.trim()}));
    } else if (ok == true && mounted) {
      toast(context, tr('Name and phone are required'));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Paged<CustomerItem>>(
        future: future,
        builder: (context, snap) {
          final list = snap.data?.items ?? [];
          final meta = snap.data?.meta ?? {};
          final sel = widget.selected;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Text(tr('STEP 1: CUSTOMER SELECTION'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: C.secondary)),
              const Spacer(),
              Text(tr('Step 2: Details'), style: const TextStyle(fontSize: 10, color: C.sub)),
            ]),
            const SizedBox(height: 8),
            Text(tr('Who is this order for?'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            Text(tr('Select a recorded buyer or initialize a new customer profile.'), style: const TextStyle(color: C.sub, fontSize: 13)),
            const SizedBox(height: 12),
            SearchField(tr('Search existing customer (name or phone)'), onSubmitted: (v) => setState(() => future = api.customers(search: v.trim()))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Stat(tr('Active repeat'), n(meta['total'] ?? '–'), dot: C.secondary, sub: tr('accounts'))),
              const SizedBox(width: 12),
              Expanded(child: Stat(tr('Dhaka region'), '${n(meta['dhaka_pct'] ?? '–')}%', dot: C.tertiary, sub: tr('coverage'))),
            ]),
            const SizedBox(height: 14),
            SectionLabel(tr('Recent customers'), trailing: Text(tr('{n} shown', {'n': list.length}), style: const TextStyle(fontSize: 11, color: C.sub))),
            if (snap.connectionState != ConnectionState.done) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            if (snap.hasError) Text('${snap.error}', style: const TextStyle(color: C.sub)),
            for (final c in list)
              AppCard(
                onTap: () => widget.onSelect(c),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(sel?.id == c.id && sel != null ? Icons.radio_button_checked : Icons.radio_button_off, color: sel?.id == c.id ? C.primary : C.neutral),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))), Tag(tr('{n} orders', {'n': c.totalOrders}))]),
                      Text('${c.phone}  ·  ${c.city}', style: mono(11, C.sub)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, children: [
                        if (c.address.isNotEmpty) Tag(tr('Address on file')),
                        if (c.lastOrderAt != null) Tag(tr('Last: {time}', {'time': timeAgo(c.lastOrderAt)})),
                      ]),
                    ]),
                  ),
                ]),
              ),
            DashedButton(tr('Create New Customer'), Icons.add, createNew),
            if (sel != null)
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(tr('SELECTED ADDRESS SUMMARY'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: C.sub)),
                    const Spacer(),
                    GestureDetector(onTap: widget.onEditNote, child: Text(tr('Edit Notes'), style: const TextStyle(fontSize: 12, color: C.secondary, fontWeight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 6),
                  Text(sel.area.isEmpty ? tr('No address on file') : sel.area, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(children: [const Icon(Icons.info_outline, size: 13, color: C.sub), const SizedBox(width: 4), Text(tr('COD Available'), style: const TextStyle(fontSize: 11, color: C.sub))]),
                ]),
              ),
          ]);
        },
      );
}

class _ProductStep extends StatefulWidget {
  final List<CartLine> cart;
  final String notes;
  final VoidCallback onChanged, onEditNote;
  const _ProductStep({required this.cart, required this.notes, required this.onChanged, required this.onEditNote});
  @override
  State<_ProductStep> createState() => _ProductStepState();
}

class _ProductStepState extends State<_ProductStep> {
  List<ProdCategory> cats = [];
  int cat = 0;
  String query = '';
  late Future<Paged<ProductItem>> future = api.products();

  @override
  void initState() {
    super.initState();
    api.categories().then((c) => mounted ? setState(() => cats = c.take(5).toList()) : null).catchError((_) {});
  }

  void reload() => setState(() => future = api.products(search: query, category: cat == 0 ? null : cats[cat - 1].id));

  void add(ProductItem p) {
    final ex = widget.cart.where((l) => l.product.id == p.id).firstOrNull;
    if (ex != null) {
      if (ex.qty < p.stock) ex.qty++;
    } else {
      widget.cart.add(CartLine(p, 1));
    }
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    final sub = cart.fold<double>(0, (a, l) => a + l.total);
    return FutureBuilder<Paged<ProductItem>>(
      future: future,
      builder: (context, snap) {
        final list = snap.data?.items ?? [];
        return ListView(padding: const EdgeInsets.all(16), children: [
          SearchField(tr('Search products by name or SKU...'), onSubmitted: (v) {
            query = v.trim();
            reload();
          }),
          const SizedBox(height: 10),
          FilterChips([tr('All Catalog'), ...cats.map((c) => c.name)], cat, (i) {
            cat = i;
            reload();
          }),
          SectionLabel(tr('Available Products ({n} ready)', {'n': list.length}), trailing: Text(api.store?.name ?? '', style: const TextStyle(fontSize: 11, color: C.secondary, fontWeight: FontWeight.w700))),
          if (snap.connectionState != ConnectionState.done) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (snap.hasError) Text('${snap.error}'),
          for (final p in list)
            AppCard(
              child: Row(children: [
                ProductThumb(p, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(p.categories.join(' / '), style: const TextStyle(fontSize: 12, color: C.sub)),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: money(p.price), style: const TextStyle(fontWeight: FontWeight.w800)),
                      TextSpan(text: '  •  ${tr('In stock: {n}', {'n': p.stock})}', style: const TextStyle(fontSize: 11, color: C.sub)),
                    ])),
                  ]),
                ),
                OutlinedButton.icon(
                  onPressed: p.stock <= 0 ? null : () => add(p),
                  icon: const Icon(Icons.add, size: 14),
                  label: Text(tr('Add')),
                  style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: C.text), visualDensity: VisualDensity.compact),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.shopping_bag_outlined, size: 18),
                  const SizedBox(width: 8),
                  Text(tr('Selected Items ({n})', {'n': cart.length}), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Tag(tr('Draft Line Items')),
                ]),
              ),
              if (cart.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Text(tr('No products added yet.'), style: const TextStyle(color: C.sub))),
              for (final l in cart) ...[
                const Divider(height: 1, color: C.line),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.product.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(tr('{price} unit', {'price': money(l.product.price)}), style: const TextStyle(fontSize: 11, color: C.sub)),
                        GestureDetector(
                          onTap: () {
                            cart.remove(l);
                            widget.onChanged();
                          },
                          child: Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [const Icon(Icons.delete_outline, size: 14, color: C.red), Text(' ${tr('Remove')}', style: const TextStyle(color: C.red, fontSize: 11))])),
                        ),
                      ]),
                    ),
                    Container(
                      decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(8)),
                      child: Row(children: [
                        InkWell(onTap: l.qty > 1 ? () { l.qty--; widget.onChanged(); } : null, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.remove, size: 16))),
                        Text(n(l.qty), style: const TextStyle(fontWeight: FontWeight.w800)),
                        InkWell(onTap: l.qty < l.product.stock ? () { l.qty++; widget.onChanged(); } : null, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.add, size: 16))),
                      ]),
                    ),
                    SizedBox(
                      width: 78,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(tr('LINE TOTAL'), style: const TextStyle(fontSize: 8, color: C.sub)),
                      ]),
                    ),
                  ]),
                ),
              ],
              const Divider(height: 1, color: C.line),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Text(tr('Subtotal'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Flexible(child: Text('  ${tr('Taxes & shipping added in Step 3')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: C.sub))),
                  const Spacer(),
                  Text(money(sub), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                ]),
              ),
            ]),
          ),
          AppCard(
            onTap: widget.onEditNote,
            child: Row(children: [
              const Icon(Icons.edit_note, color: C.sub),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Fulfillment Note (Optional)'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text(widget.notes.isEmpty ? tr('Add packaging instructions or promo tag') : widget.notes, style: const TextStyle(fontSize: 11, color: C.sub)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: C.sub),
            ]),
          ),
        ]);
      },
    );
  }
}

class _ReviewStep extends StatelessWidget {
  final CustomerItem buyer;
  final List<CartLine> cart;
  final DeliverySettings? delivery;
  final Object? error;
  final VoidCallback onRetry;
  final double fee;
  final int zone;
  final bool bkash, prepaid;
  final ValueChanged<int> onZone;
  final ValueChanged<bool> onPrepaid;
  final VoidCallback onEditBuyer;
  const _ReviewStep({required this.buyer, required this.cart, required this.delivery, required this.error, required this.onRetry, required this.fee, required this.zone, required this.bkash, required this.prepaid, required this.onZone, required this.onPrepaid, required this.onEditBuyer});

  @override
  Widget build(BuildContext context) {
    final sub = cart.fold<double>(0, (a, l) => a + l.total);
    final zones = delivery?.zones ?? const [];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [Text(tr('Delivery & Review'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)), const Spacer(), Text(tr('75% Completed'), style: const TextStyle(fontSize: 11, color: C.sub))]),
      const SizedBox(height: 12),
      SectionLabel(tr('Customer & delivery'), trailing: GestureDetector(onTap: onEditBuyer, child: Text(tr('Edit Link'), style: const TextStyle(fontSize: 11, color: C.secondary, fontWeight: FontWeight.w700)))),
      AppCard(
        child: Column(children: [
          Row(children: [
            Avatar(initialsOf(buyer.name), size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(buyer.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(buyer.phone, style: mono(11, C.sub)),
              ]),
            ),
            if (buyer.verified) Tag(tr('Verified')),
          ]),
          const Divider(height: 20, color: C.line),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.location_on_outlined, size: 18, color: C.sub),
            const SizedBox(width: 8),
            Expanded(child: Text(buyer.area.isEmpty ? tr('No address provided') : buyer.area, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ]),
      ),
      SectionLabel(tr('Delivery method')),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                OutlinedButton(onPressed: onRetry, child: Text(tr('Retry'))),
              ]),
            )
          else if (delivery == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          for (final (i, z) in zones.indexed) ...[
            if (i > 0) const Divider(height: 1, color: C.line),
            InkWell(
              onTap: () => onZone(i),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(zone == i ? Icons.radio_button_checked : Icons.radio_button_off, color: zone == i ? C.primary : C.neutral),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr(z.label), style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text(money(deliveryFee(z.fee, sub, delivery!.freeShippingThreshold)), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ],
        ]),
      ),
      SectionLabel(tr('Payment method')),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          _pay(false, Pay.cod, tr('Cash on Delivery'), tr('Customer pays cash when the parcel arrives')),
          if (bkash) ...[
            const Divider(height: 1, color: C.line),
            _pay(true, Pay.bkash, tr('bKash — pay before delivery'), tr('Customer gets a payment link by SMS. The order confirms itself when they pay.')),
          ],
        ]),
      ),
      SectionLabel(tr('Order summary'), trailing: Text(tr('{n} items', {'n': cart.length}), style: const TextStyle(fontSize: 11, color: C.sub))),
      AppCard(
        child: Column(children: [
          for (final l in cart)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text('${l.product.title} × ${n(l.qty)}', style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          KeyValue(tr('Delivery Fee'), money(fee)),
          const Divider(color: C.line),
          KeyValue(tr('TOTAL'), money(sub + fee), bold: true),
        ]),
      ),
    ]);
  }

  Widget _pay(bool value, Pay pay, String t, String s) => InkWell(
        onTap: () => onPrepaid(value),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(prepaid == value ? Icons.radio_button_checked : Icons.radio_button_off, color: prepaid == value ? C.primary : C.neutral),
            const SizedBox(width: 12),
            PayLogo(pay, height: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(s, style: const TextStyle(fontSize: 11, color: C.sub)),
              ]),
            ),
          ]),
        ),
      );
}
