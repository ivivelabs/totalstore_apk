import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'customer.dart';
import 'delivery_settings.dart';
import 'payment_settings.dart';
import 'profile.dart';
import 'sales.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final u = api.user, s = api.store;
    return Scaffold(
      body: SafeArea(
        child: Loader<Stats>(
          load: api.stats,
          builder: (context, st, reload) => ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
            Row(children: [
              StoreMark(url: s?.logoUrl, size: 26),
              const SizedBox(width: 8),
              Flexible(child: Text(s?.name ?? 'KenaBecha', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
              const Spacer(),
              const Icon(Icons.search),
              const SizedBox(width: 14),
              GestureDetector(onTap: () => soon(context, tr('Help')), child: const Icon(Icons.help_outline)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Text(tr('More'), style: Txt.title()),
              const Spacer(),
              Pill(tr('Accepting Orders'), C.green),
            ]),
            const SizedBox(height: 12),
            AppCard(
              onTap: () => _switchStore(context),
              child: Column(children: [
                Row(children: [
                  GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                    child: const MeAvatar(size: 52),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Flexible(child: Text(u?.name ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))), const SizedBox(width: 6), if (s?.isOwner == true) Tag(tr('Owner'))]),
                      Text('${s?.name ?? ''} (#STORE-${s?.id})', style: const TextStyle(fontSize: 12, color: C.sub)),
                      if (api.stores.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(99)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.swap_horiz, size: 14, color: C.primary),
                              const SizedBox(width: 4),
                              Text(tr('Switch store ({n})', {'n': api.stores.length}), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.primary)),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                  Icon(api.stores.length > 1 ? Icons.swap_horiz : Icons.chevron_right, color: C.sub),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _kpi(tr('MERCHANT LEVEL'), '—')),
                  const SizedBox(width: 10),
                  Expanded(child: _kpi(tr('FULFILLMENT RATE'), st.fulfillmentRate == null ? '—' : '${n(st.fulfillmentRate)}%')),
                ]),
              ]),
            ),
            SectionLabel(tr('Business')),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _row(Icons.people_outline, tr('Customers'), tr('{n} accounts registered', {'n': st.customers}), null, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomersScreen()))),
                const Divider(height: 1, color: C.line),
                _row(Icons.insights, tr('Sales & Analytics'), tr('{amount} today', {'amount': money(st.todaySales)}), st.changePct == null ? null : '${st.changePct! >= 0 ? '+' : ''}${n(st.changePct)}%', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesScreen()))),
              ]),
            ),
            SectionLabel(tr('Store & fulfillment')),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _row(Icons.storefront_outlined, tr('Store Profile & Hours'), tr('Not set'), null, () => soon(context, tr('Store profile'))),
                const Divider(height: 1, color: C.line),
                _row(Icons.local_shipping_outlined, tr('Delivery Settings'), tr('Zones, fees & couriers'), null, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeliverySettingsScreen()))),
                const Divider(height: 1, color: C.line),
                _row(Icons.payments_outlined, tr('Payment Methods'), tr('Cash, bKash, cards, bank transfer'), null, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentSettingsScreen()))),
                const Divider(height: 1, color: C.line),
                _row(Icons.warehouse_outlined, tr('Inventory & Warehouses'), tr('Catalog stock'), null, () => soon(context, tr('Warehouses'))),
              ]),
            ),
            SectionLabel(tr('Preferences & app')),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _row(Icons.translate, tr('Language'), lang.isBangla ? 'বাংলা' : 'English', null, () => showLanguagePicker(context)),
                const Divider(height: 1, color: C.line),
                _row(Icons.notifications_none, tr('Push Notifications'), tr('Orders, Messages'), null, () => soon(context, tr('Push notifications'))),
                const Divider(height: 1, color: C.line),
                _row(Icons.person_outline, tr('My Profile'), tr('Photo and name'), null, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()))),
                const Divider(height: 1, color: C.line),
                _row(Icons.help_outline, tr('Help & Support'), null, null, () => soon(context, tr('Support'))),
              ]),
            ),
            const SizedBox(height: 4),
            Material(
              color: const Color(0xFFFDECEC),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: api.logout,
                child: Padding(padding: const EdgeInsets.all(16), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.logout, color: C.red, size: 18), const SizedBox(width: 8), Text(tr('Log out'), style: const TextStyle(color: C.red, fontWeight: FontWeight.w700))])),
              ),
            ),
            const SizedBox(height: 12),
            const Center(child: Text('KenaBecha Merchant v1.0.0', style: TextStyle(fontSize: 11, color: C.sub))),
          ]),
        ),
      ),
    );
  }

  Widget _kpi(String k, String v) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: const TextStyle(fontSize: 9, color: C.sub, fontWeight: FontWeight.w700)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ]),
      );

  Widget _row(IconData i, String t, String? sub, String? badge, VoidCallback onTap) => ListTile(
        leading: Icon(i),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 11)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (badge != null) Text(badge, style: TextStyle(color: badge.startsWith('-') ? C.red : C.green, fontWeight: FontWeight.w700, fontSize: 12)),
          const Icon(Icons.chevron_right),
        ]),
        onTap: onTap,
      );

  void _switchStore(BuildContext context) => showStoreSwitcher(context);

}
