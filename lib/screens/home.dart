import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../notifier.dart';
import '../shell.dart';
import '../theme.dart';
import '../widgets.dart';
import 'order_detail.dart';
import 'profile.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  Future<(Stats, List<OrderSummary>)> _load() async {
    final r = await Future.wait([api.stats(), api.orders(perPage: 4)]);
    return (r[0] as Stats, (r[1] as Paged<OrderSummary>).items);
  }

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12 ? tr('Good morning') : h < 17 ? tr('Good afternoon') : tr('Good evening');
  }

  void _open(int filter) {
    ordersFilter.value = filter;
    onNavigate(1);
  }

  @override
  Widget build(BuildContext context) {
    final first = (api.user?.name ?? '').split(' ').first;
    return Scaffold(
      body: SafeArea(
        child: Loader<(Stats, List<OrderSummary>)>(
          load: _load,
          poll: const Duration(seconds: 30),
          builder: (context, d, reload) {
            final (s, recent) = d;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), physics: const AlwaysScrollableScrollPhysics(), children: [
              _header(context, first),
              const SizedBox(height: 16),
              _todayCard(s),
              const SizedBox(height: 8),
              SectionLabel(tr('Needs attention'),
                  trailing: Text(tr('Tap to open'), style: const TextStyle(fontSize: 12, color: C.sub))),
              Row(children: [
                Expanded(child: _attn(tr('To confirm'), s.woo['pending'] ?? 0, Icons.pending_actions, 1, highlight: true)),
                const SizedBox(width: 10),
                Expanded(child: _attn(tr('Processing'), s.woo['processing'] ?? 0, Icons.local_shipping_outlined, 2)),
                const SizedBox(width: 10),
                Expanded(child: _attn(tr('On hold'), s.woo['on-hold'] ?? 0, Icons.pause_circle_outline, 3)),
              ]),
              const SizedBox(height: 8),
              SectionLabel(tr('Recent orders'),
                  trailing: GestureDetector(
                    onTap: () => _open(0),
                    child: Text(tr('View all →'), style: const TextStyle(fontSize: 13, color: C.secondary, fontWeight: FontWeight.w700)),
                  )),
              if (recent.isEmpty) AppCard(child: Text(tr('No orders yet.'), style: const TextStyle(color: C.sub))),
              if (recent.isNotEmpty)
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (final (i, o) in recent.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 64, color: C.line),
                      InkWell(
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(o.id)));
                          reload(silent: true);
                          notifier.refreshToConfirm();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(children: [
                            Avatar(initialsOf(o.customerName), size: 38),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(o.customerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text('#${o.shortNumber}', style: mono(12, C.sub)),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(money(o.total), style: Txt.heading(15)),
                              const SizedBox(height: 4),
                              Pill(o.label, o.color, dot: false),
                            ]),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ),
            ]);
          },
        ),
      ),
    );
  }

  /// Logo, greeting, the store (tap to switch when there are several) and the new-order bell.
  Widget _header(BuildContext context, String first) {
    final several = api.stores.length > 1;
    return Row(children: [
      StoreMark(url: api.store?.logoUrl, size: 42),
      const SizedBox(width: 12),
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: several ? () => showStoreSwitcher(context) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('{greeting}, {name}', {'greeting': _greeting, 'name': first}), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.sub)),
            Row(children: [
              Flexible(child: Text(api.store?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.heading(22))),
              if (several) Icon(Icons.expand_more, size: 22, color: C.sub, semanticLabel: tr('Switch store')),
            ]),
          ]),
        ),
      ),
      ListenableBuilder(
        listenable: notifier,
        builder: (_, _) => IconButton(
          tooltip: tr('New orders'),
          onPressed: () {
            notifier.clearUnseen();
            _open(1);
          },
          style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: C.line)),
          icon: Badge(
            isLabelVisible: notifier.unseen > 0,
            label: Text(n(notifier.unseen)),
            backgroundColor: C.red,
            child: const Icon(Icons.notifications_none, color: C.primary),
          ),
        ),
      ),
      const SizedBox(width: 6),
      // Like the employee app: your photo (or initials) top-right opens your profile.
      InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
        child: const MeAvatar(size: 40),
      ),
    ]);
  }

  /// Today's sales in the ink card: the one number a merchant opens the app for.
  Widget _todayCard(Stats s) {
    final pct = s.changePct;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(tr("Today's sales"), style: const TextStyle(fontSize: 13, color: Colors.white70, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (pct != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(99)),
              child: Text(tr('{change}% vs yesterday', {'change': '${pct >= 0 ? '↗ +' : '↘ '}${n(pct)}'}), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.primary)),
            ),
        ]),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(s.todaySales), style: Txt.figure(38, Colors.white))),
        const SizedBox(height: 4),
        Text(tr('{amount} paid', {'amount': money(s.todayPaid)}), style: const TextStyle(fontSize: 12, color: Colors.white60)),
        const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1, color: Colors.white12)),
        Row(children: [
          Expanded(child: _darkStat(tr('Orders today'), n(s.todayOrders))),
          Expanded(child: _darkStat(tr('Processed'), n(s.todayProcessed))),
          Expanded(child: _darkStat(tr('To confirm'), n(s.woo['pending'] ?? 0), accent: true)),
        ]),
      ]),
    );
  }

  Widget _darkStat(String label, String value, {bool accent = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Txt.figure(22, accent ? C.brand : Colors.white)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
      ]);

  Widget _attn(String label, int count, IconData icon, int filter, {bool highlight = false}) {
    final hot = highlight && count > 0;
    return Material(
      color: hot ? C.tint : C.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: hot ? C.brand : C.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(filter),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: hot ? C.primary : C.sub),
            const SizedBox(height: 10),
            Text(n(count), style: Txt.figure(26)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.sub, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
