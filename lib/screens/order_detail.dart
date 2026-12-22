import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';
import '../call_log.dart';
import '../contact.dart';
import '../pay_badge.dart';
import 'customer.dart';
import 'fulfillment.dart';
import 'order_tracking.dart';
import 'send_courier.dart';
import 'status_change.dart';

class OrderDetailScreen extends StatefulWidget {
  final int id;
  const OrderDetailScreen(this.id, {super.key});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  OrderDetail? order;
  Object? error;
  bool busy = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final o = await api.order(widget.id);
      if (mounted) setState(() => (order = o, error = null));
    } catch (e) {
      if (mounted && order == null) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (o == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$error', style: const TextStyle(color: C.sub)),
                  OutlinedButton(onPressed: load, child: Text(tr('Retry'))),
                ]),
        ),
      );
    }
    final w = o.woo;
    final awaitingBkash = o.bkashAwaiting && w == Woo.pending;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Order #{number}', {'number': o.shortNumber}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, size: 20),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: receiptText(o)));
              toast(context, tr('Order summary copied'));
            },
          ),
          IconButton(icon: const Icon(Icons.more_vert), onPressed: () => soon(context, tr('More actions'))),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
          AppCard(
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: w.color.withValues(alpha: .12), shape: BoxShape.circle),
                child: Icon(w.icon, size: 20, color: w.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(w.label, style: TextStyle(color: w.color, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(w.hint, style: const TextStyle(fontSize: 12, color: C.sub)),
                  Text(tr('Placed {time}', {'time': placedAt(o.createdAt)}), style: const TextStyle(fontSize: 11, color: C.neutral)),
                ]),
              ),
              if (awaitingBkash) Pill(tr('Awaiting bKash'), const Color(0xFFE2136E), icon: Icons.hourglass_top),
            ]),
          ),
          if (w == Woo.processing) _fulfillmentCard(o),
          _courierCard(o),
          if (awaitingBkash)
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 18, color: Color(0xFFE2136E)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr('Waiting for the customer to pay with bKash'), style: const TextStyle(fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 6),
                Text(tr('A payment link was texted to the customer. The order confirms itself the moment bKash receives the money.'), style: const TextStyle(fontSize: 12, color: C.sub)),
                if (o.paymentLink.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SmallButton(tr('Copy payment link'), icon: Icons.link, onPressed: () {
                    Clipboard.setData(ClipboardData(text: o.paymentLink));
                    toast(context, tr('Payment link copied'));
                  }),
                ],
              ]),
            ),
          SectionLabel(tr('Customer details')),
          AppCard(
            child: Column(children: [
              Row(children: [
                Avatar(initialsOf(o.customerName), size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: o.customerId == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerScreen(o.customerId!))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.customerName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(o.customerPhone, style: mono(12, C.sub)),
                    ]),
                  ),
                ),
                SmallButton(tr('Call'), icon: Icons.call, onPressed: () => callAndLog(context, o).then((c) => c != null ? load() : null)),
              ]),
              const Divider(height: 22, color: C.line),
              Row(children: [
                Icon(o.verified ? Icons.verified_user_outlined : Icons.person_outline, size: 16, color: C.sub),
                const SizedBox(width: 6),
                Text(tr(o.verified ? 'Verified Merchant Buyer' : 'New buyer'), style: const TextStyle(fontSize: 12, color: C.sub)),
                const Spacer(),
                Text(tr('{n} Previous Orders', {'n': o.customerOrders > 0 ? o.customerOrders - 1 : 0}), style: const TextStyle(fontSize: 12, color: C.sub)),
              ]),
            ]),
          ),
          SectionLabel(
            o.calls.isEmpty ? tr('Calls') : tr('Calls ({n})', {'n': o.calls.length}),
            trailing: GestureDetector(
              onTap: () => logCallSheet(context, o).then((c) => c != null ? load() : null),
              child: Text(tr('+ Log a call'), style: const TextStyle(color: C.secondary, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
          if (o.calls.isEmpty)
            AppCard(child: Text(tr('No calls yet. Tap Call above; after the call you can note how it went.'), style: const TextStyle(fontSize: 13, color: C.sub)))
          else
            CallHistory(o.calls),
          if (o.area.isNotEmpty) ...[
            SectionLabel(tr('Delivery address')),
            AppCard(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.location_on_outlined, color: C.sub),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(o.address.isEmpty ? o.city : o.address, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    if (o.address.isNotEmpty && o.city.isNotEmpty) Text(o.city),
                    if (o.zone.isNotEmpty) ...[const SizedBox(height: 6), Tag(zoneLabel(o.zone))],
                  ]),
                ),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: o.area));
                    toast(context, tr('Address copied'));
                  },
                  child: Text(tr('Copy →'), style: const TextStyle(color: C.secondary, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ]),
            ),
          ],
          SectionLabel(tr('Ordered items ({n})', {'n': o.items.length}), trailing: Text(tr('SKU VERIFIED'), style: const TextStyle(fontSize: 10, color: C.sub))),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (i, l) in o.items.indexed) ...[
                if (i > 0) const Divider(height: 1, color: C.line),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(color: C.chip, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.checkroom, color: C.sub),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        if (l.variant.isNotEmpty) Text(l.variant, style: const TextStyle(fontSize: 12, color: C.sub)),
                        Text('${money(l.price)} × ${n(l.quantity)}', style: mono(11, C.sub)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(l.total), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Tag(tr('Qty {n}', {'n': l.quantity})),
                    ]),
                  ]),
                ),
              ],
            ]),
          ),
          SectionLabel(tr('Payment summary')),
          AppCard(
            child: Column(children: [
              KeyValue(tr('Subtotal'), money(o.subtotal)),
              if (o.discount > 0) KeyValue(tr('Discount'), '-${money(o.discount)}'),
              KeyValue(tr('Delivery Fee'), money(o.shippingFee)),
              const Divider(color: C.line),
              KeyValue(tr('Total'), money(o.total), bold: true),
              PayLine(method: o.paymentMethod, paid: o.paymentStatus == 'paid', awaiting: o.bkashAwaiting),
              if (o.hasGatewayPayment) ...[
                const Divider(color: C.line),
                if (o.payerNumber.isNotEmpty) CopyRow(tr('{gateway} number', {'gateway': o.payGateway == 'bkash' ? 'bKash' : o.payGateway}), o.payerNumber),
                if (o.trxId.isNotEmpty) CopyRow(tr('Transaction ID'), o.trxId),
              ],
            ]),
          ),
          if (o.notes.isNotEmpty) ...[SectionLabel(tr('Notes')), AppCard(child: Text(o.notes))],
        ]),
      ),
      bottomNavigationBar: BottomAction(children: [
        if (awaitingBkash)
          GhostButton(tr('Mark as Processing (paid another way)'), icon: Icons.check_circle_outline, onPressed: busy ? null : () => _change(o, Woo.processing))
        else if (w == Woo.pending)
          PrimaryButton(tr('MARK AS PROCESSING'), icon: Icons.autorenew, onPressed: busy ? null : () => _change(o, Woo.processing))
        else if (w == Woo.processing)
          PrimaryButton(tr('MARK AS COMPLETED'), icon: Icons.check_circle, onPressed: busy ? null : () => _change(o, Woo.completed))
        else if (w == Woo.onHold)
          PrimaryButton(tr('RESUME PROCESSING'), icon: Icons.play_arrow, onPressed: busy ? null : () => _change(o, Woo.processing)),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _change(o, null),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: Text(o.next.isEmpty ? tr('Status: {status}', {'status': w.label}) : tr('Change status')),
                style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: C.line), padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: o.id, openChat: true))),
                icon: const Icon(Icons.chat_outlined, size: 16),
                label: Text(tr('Message Buyer')),
                style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: C.line), padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _change(OrderDetail o, Woo? target) async {
    final changed = await changeStatus(context, o, target: target);
    if (!changed) return;
    await load();
    if (mounted) toast(context, tr('Status updated'));
  }

  /// Warehouse steps that live inside Processing: Confirmed -> Packed -> Shipped.
  /// Parcel booking with Steadfast / Pathao / RedX.
  Widget _courierCard(OrderDetail o) {
    final c = o.courierInfo;
    final bookable = !const [Woo.completed, Woo.cancelled, Woo.refunded, Woo.failed].contains(o.woo);
    if (c == null && !bookable) return const SizedBox.shrink();

    Future<void> book() async {
      final booked = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SendCourierScreen(o.id, o.shortNumber)));
      if (booked == true) load();
    }

    Future<void> act(Future<String> Function() call) async {
      setState(() => busy = true);
      try {
        final msg = await call();
        if (mounted) toast(context, msg);
      } catch (e) {
        if (mounted) toast(context, '$e');
      }
      if (mounted) setState(() => busy = false);
      load();
    }

    final tone = c == null ? C.neutral : (c.delivered ? C.green : (c.problem ? C.red : C.secondary));
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.local_shipping_outlined, size: 18, color: tone),
          const SizedBox(width: 8),
          Expanded(child: Text(c == null ? tr('Not sent to a courier yet') : c.providerName, style: const TextStyle(fontWeight: FontWeight.w800))),
          if (c != null) Pill(c.statusLabel, tone),
        ]),
        if (c != null) ...[
          const SizedBox(height: 6),
          if (c.consignmentId.isNotEmpty) CopyRow(tr('Consignment'), c.consignmentId),
          if (c.codAmount != null) KeyValue(tr('Cash to collect'), '৳${n(c.codAmount!.toStringAsFixed(0))}'),
          if (c.deliveryFee != null) KeyValue(tr('Delivery fee'), '৳${n(c.deliveryFee!.toStringAsFixed(0))}'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            SmallButton(tr('Check status'), icon: Icons.refresh, onPressed: busy ? null : () => act(() => api.syncCourier(o.id))),
            if (c.canCancel)
              SmallButton(tr('Cancel parcel'), icon: Icons.close, onPressed: busy
                  ? null
                  : () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: Text(tr('Cancel this parcel?')),
                          content: Text(tr('The courier booking is cancelled. You can book the order again afterwards.')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Keep'))),
                            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Cancel parcel'))),
                          ],
                        ),
                      );
                      if (ok == true) act(() => api.cancelCourier(o.id));
                    }),
            if (!c.live && bookable) SmallButton(tr('Book again'), icon: Icons.local_shipping_outlined, onPressed: book),
          ]),
          if (c.live && !c.canCancel)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('To cancel, use the {courier} merchant panel.', {'courier': c.providerName}), style: const TextStyle(fontSize: 11, color: C.sub)),
            ),
        ] else ...[
          const SizedBox(height: 10),
          GhostButton(tr('Send to courier'), icon: Icons.local_shipping_outlined, onPressed: book),
        ],
      ]),
    );
  }

  Widget _fulfillmentCard(OrderDetail o) {
    final step = switch (o.status) { 'packed' => 1, 'shipped' => 2, _ => 0 };
    Widget dot(int i, String t) => Expanded(
          child: Column(children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: i <= step ? C.primary : C.line, shape: BoxShape.circle),
              child: Icon(i < step ? Icons.check : Icons.circle, size: i < step ? 14 : 6, color: i <= step ? Colors.white : C.neutral),
            ),
            const SizedBox(height: 4),
            Text(tr(t), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: i == step ? C.text : C.sub)),
          ]),
        );
    return AppCard(
      child: Column(children: [
        Row(children: [dot(0, 'Confirmed'), dot(1, 'Packed'), dot(2, 'Shipped')]),
        const SizedBox(height: 12),
        GhostButton(tr(step == 0 ? 'Open packing checklist' : step == 1 ? 'Hand to courier / mark shipped' : 'View fulfillment'), icon: Icons.inventory_2_outlined, onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => FulfillmentScreen(o.id)));
          load();
        }),
      ]),
    );
  }
}

String zoneLabel(String z) {
  final label = const {'inside_dhaka': 'Inside Dhaka', 'sub_dhaka': 'Sub-Dhaka', 'outside_dhaka': 'Outside Dhaka'}[z];
  return label == null ? z : tr(label);
}

void callCustomer(BuildContext context, String phone) => callPhone(context, phone);

String receiptText(OrderDetail o) => [
      '${tr('Order #{number}', {'number': o.shortNumber})} — ${api.store?.name ?? ''}',
      for (final l in o.items) '${n(l.quantity)} × ${l.name}  ${money(l.total)}',
      tr('Delivery: {amount}', {'amount': money(o.shippingFee)}),
      tr('Total: {amount} ({method})', {'amount': money(o.total), 'method': o.paymentMethod.toUpperCase()}),
    ].join('\n');
