import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class SalesScreen extends StatelessWidget {
  const SalesScreen({super.key});

  static const stages = [
    ('new', 'New', C.neutral),
    ('confirmed', 'Confirmed', Color(0xFF555555)),
    ('preparing', 'Preparing', C.secondary),
    ('ready', 'Ready to Ship', C.tertiary),
    ('shipped', 'Shipped', C.primary),
    ('delivered', 'Delivered', C.green),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: TextButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.chevron_left), label: Text(tr('More'))),
          leadingWidth: 90,
          title: Text(tr('Sales & Performance'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          actions: [Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Tag(tr('Today ▾'))))],
        ),
        body: Loader<Stats>(
          load: api.stats,
          poll: const Duration(seconds: 30),
          builder: (context, s, reload) {
            final pct = s.changePct;
            final payTotal = s.cod + s.digital;
            return ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
              Row(children: [
                Text(tr('● LIVE PERFORMANCE'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: C.secondary)),
                const Spacer(),
                Text(tr('Updated just now'), style: const TextStyle(fontSize: 10, color: C.sub)),
              ]),
              const SizedBox(height: 8),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(tr('TOTAL SALES'), style: const TextStyle(fontSize: 10, color: C.sub, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    if (pct != null) Pill('${pct >= 0 ? '↗ +' : '↘ '}${n(pct)}%', pct >= 0 ? C.secondary : C.red, dot: false),
                  ]),
                  Text(money(s.todaySales), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                  Row(children: [
                    const Icon(Icons.receipt_long_outlined, size: 13, color: C.sub),
                    Text(' ${tr('{n} Orders processed', {'n': s.todayOrders})}', style: const TextStyle(fontSize: 12, color: C.sub)),
                    const Spacer(),
                    Text(tr('vs yesterday'), style: const TextStyle(fontSize: 11, color: C.sub)),
                  ]),
                ]),
              ),
              Row(children: [
                Expanded(child: Stat(tr('Avg order value'), money(s.avgOrder), sub: tr('{change} vs yesterday', {'change': '${s.avgChange >= 0 ? '+' : '-'}${money(s.avgChange.abs())}'}))),
                const SizedBox(width: 12),
                Expanded(child: Stat(tr('Repeat rate'), '${n(s.repeatRate)}%', sub: tr('{n} Returning', {'n': s.returning}))),
              ]),
              const SizedBox(height: 12),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Order Pipeline'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(tr('Real-time fulfillment stages'), style: const TextStyle(fontSize: 11, color: C.sub)),
                      ]),
                    ),
                    Tag(tr('{n} Total', {'n': s.totalPipeline})),
                  ]),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: s.totalPipeline == 0
                        ? Container(height: 8, color: C.line)
                        : Row(children: [for (final st in stages) if ((s.pipeline[st.$1]?.orders ?? 0) > 0) Expanded(flex: s.pipeline[st.$1]!.orders, child: Container(height: 8, color: st.$3))]),
                  ),
                  const SizedBox(height: 6),
                  for (final st in stages)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: st.$3, shape: BoxShape.circle)),
                        const SizedBox(width: 10),
                        Text(tr(st.$2), style: const TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text(tr('{n} orders', {'n': s.pipeline[st.$1]?.orders ?? 0}), style: const TextStyle(fontSize: 11, color: C.sub)),
                        const SizedBox(width: 12),
                        SizedBox(width: 80, child: Text(money(s.pipeline[st.$1]?.amount ?? 0), textAlign: TextAlign.right, style: mono(12, null, FontWeight.w600))),
                      ]),
                    ),
                ]),
              ),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Payment Distribution'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(tr('Method share by processed revenue'), style: const TextStyle(fontSize: 11, color: C.sub)),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: payTotal == 0
                        ? Container(height: 8, color: C.line)
                        : Row(children: [
                            if (s.cod > 0) Expanded(flex: (s.cod * 100).round(), child: Container(height: 8, color: C.primary)),
                            if (s.digital > 0) Expanded(flex: (s.digital * 100).round(), child: Container(height: 8, color: C.secondary)),
                          ]),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _pay(tr('Cash on Delivery'), s.cod, payTotal, C.primary)),
                    const SizedBox(width: 8),
                    Expanded(child: _pay(tr('Pre-paid / Digital'), s.digital, payTotal, C.secondary)),
                  ]),
                ]),
              ),
              GhostButton(tr("Download Today's Manifest (PDF)"), icon: Icons.description_outlined, onPressed: () => soon(context, tr('The manifest export'))),
              Padding(padding: const EdgeInsets.only(top: 6), child: Center(child: Text(tr('Includes batch invoices, tracking IDs & barcodes'), style: const TextStyle(fontSize: 10, color: C.sub)))),
            ]);
          },
        ),
      );

  Widget _pay(String k, double v, double total, Color c) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('● $k', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c)),
          Row(children: [
            Text(total == 0 ? '${n(0)}%' : '${n((v / total * 100).round())}%', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const Spacer(),
            Text(money(v), style: mono(10, C.sub)),
          ]),
        ]),
      );
}
