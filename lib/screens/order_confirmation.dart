import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../pay_badge.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';
import 'order_detail.dart';

class OrderConfirmationScreen extends StatelessWidget {
  final OrderDetail o;
  const OrderConfirmationScreen(this.o, {super.key});

  @override
  Widget build(BuildContext context) {
    final paid = o.paymentStatus == 'paid';
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(children: [const Icon(Icons.circle, size: 8, color: C.secondary), const SizedBox(width: 8), Text(tr('Order Confirmation'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))]),
        actions: [IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.popUntil(context, (r) => r.isFirst))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: Container(width: 72, height: 72, decoration: const BoxDecoration(color: C.primary, shape: BoxShape.circle), child: const Icon(Icons.check, color: Colors.white, size: 40))),
        const SizedBox(height: 14),
        Text(tr('Order #{number} Created!', {'number': o.shortNumber}), textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(tr('Order successfully booked. It now appears on the web dashboard too.'), textAlign: TextAlign.center, style: const TextStyle(color: C.sub, fontSize: 13)),
        const SizedBox(height: 10),
        Center(child: Pill(tr('Created {time} • Step 4 of 4 Completed', {'time': placedAt(o.createdAt)}), C.secondary, icon: Icons.schedule)),
        const SizedBox(height: 16),
        SectionLabel(tr('Order summary')),
        AppCard(
          child: Column(children: [
            _row(Icons.person_outline, tr('Customer'), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(o.customerName, style: const TextStyle(fontWeight: FontWeight.w800)), Text(o.customerPhone, style: mono(11, C.sub))])),
            const Divider(color: C.line),
            _row(Icons.local_shipping_outlined, tr('Delivery'), Text('${o.area}\n${zoneLabel(o.zone)} • ${money(o.shippingFee)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
            const Divider(color: C.line),
            _row(Icons.payments_outlined, tr('Payment'), Row(mainAxisSize: MainAxisSize.min, children: [PayLogo(payOf(o.paymentMethod), height: 20), const SizedBox(width: 6), Pill(tr(paid ? 'Paid' : (o.bkashAwaiting ? 'Awaiting bKash' : (o.paymentMethod == 'cod' ? 'Pay on delivery' : 'Unpaid'))), paid ? C.green : (o.paymentMethod == 'cod' ? C.orange : C.red), dot: false)])),
            const Divider(color: C.line),
            if (o.hasGatewayPayment) ...[
              if (o.payerNumber.isNotEmpty) CopyRow(tr('{gateway} number', {'gateway': o.payGateway == 'bkash' ? 'bKash' : o.payGateway}), o.payerNumber),
              if (o.trxId.isNotEmpty) CopyRow(tr('Transaction ID'), o.trxId),
              const Divider(color: C.line),
            ],
            _row(Icons.shopping_bag_outlined, tr('Items'), Text('${tr('{n} items', {'n': o.items.length})}\n${o.items.map((l) => '${l.name} × ${n(l.quantity)}').join(', ')}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
            const Divider(color: C.line),
            KeyValue(tr('Total Amount'), money(o.total), bold: true),
          ]),
        ),
        if (o.bkashAwaiting)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('bKash payment link sent'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(tr('The customer received an SMS. The order will be confirmed automatically once they pay.'), style: const TextStyle(fontSize: 12, color: C.sub)),
              if (o.paymentLink.isNotEmpty) ...[
                const SizedBox(height: 10),
                GhostButton(tr('Copy payment link'), icon: Icons.link, onPressed: () {
                  Clipboard.setData(ClipboardData(text: o.paymentLink));
                  toast(context, tr('Payment link copied'));
                }),
              ],
            ]),
          ),
        SectionLabel(tr('Quick fulfillment actions')),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _action(Icons.print_outlined, tr('Print Invoice / Packing Slip'), tr('Download PDF or print receipt'), () => soon(context, tr('Invoice printing'))),
            const Divider(height: 1, color: C.line),
            _action(Icons.share_outlined, tr('Share Receipt with Buyer'), tr('Copy the receipt to send by WhatsApp / SMS'), () {
              Clipboard.setData(ClipboardData(text: receiptText(o)));
              toast(context, tr('Receipt copied'));
            }),
            const Divider(height: 1, color: C.line),
            _action(Icons.inventory_2_outlined, tr('View in Fulfillment Queue'), tr('Manage ready-to-ship batches'), () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(o.id)))),
          ]),
        ),
      ]),
      bottomNavigationBar: BottomAction(children: [
        PrimaryButton(tr('Go to Order Details'), icon: Icons.arrow_forward, trailingIcon: true, onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(o.id)))),
        const SizedBox(height: 8),
        GhostButton(tr('Create Another Order'), icon: Icons.add, onPressed: () => Navigator.popUntil(context, (r) => r.isFirst)),
        TextButton(onPressed: () => Navigator.popUntil(context, (r) => r.isFirst), child: Text(tr('Back to Orders List'), style: const TextStyle(color: C.sub, fontSize: 12))),
      ]),
    );
  }

  Widget _row(IconData i, String k, Widget v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 16, color: C.sub),
          const SizedBox(width: 8),
          Text(k, style: const TextStyle(fontSize: 12, color: C.sub)),
          const SizedBox(width: 16),
          Expanded(child: Align(alignment: Alignment.centerRight, child: v)),
        ]),
      );

  Widget _action(IconData i, String t, String s, VoidCallback onTap) => ListTile(
        leading: Icon(i),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(s, style: const TextStyle(fontSize: 11)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}
