import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'create_order.dart';
import 'order_detail.dart';
import 'order_tracking.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final items = <CustomerItem>[];
  String query = '';
  int page = 1;
  bool more = false, loading = true, loadingMore = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  /// Counts the list requests, so a slow answer to an older search or filter is dropped.
  int asked = 0;

  /// The search or filter changed: the old rows don't belong to it.
  void restart() {
    items.clear();
    more = false;
    refresh();
  }

  Future<void> refresh() async {
    final ask = ++asked;
    setState(() {
      loading = items.isEmpty;
      error = null;
    });
    try {
      final r = await api.customers(search: query);
      if (!mounted || ask != asked) return;
      setState(() {
        items
          ..clear()
          ..addAll(r.items);
        more = r.more;
        page = 1;
        loading = false;
      });
    } catch (e) {
      if (mounted && ask == asked) setState(() => (error = e, loading = false));
    }
  }

  Future<void> loadMore() async {
    final ask = asked;
    setState(() => loadingMore = true);
    try {
      final r = await api.customers(search: query, page: page + 1);
      if (!mounted || ask != asked) return;
      setState(() {
        items.addAll(r.items);
        more = r.more;
        page++;
      });
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Customers'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
            SearchField(tr('Search name or phone...'), onSubmitted: (v) {
              query = v.trim();
              restart();
            }),
            const SizedBox(height: 12),
            if (loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (error != null)
              Center(
                child: Column(children: [
                  Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                  OutlinedButton(onPressed: refresh, child: Text(tr('Retry'))),
                ]),
              ),
            if (!loading && error == null && items.isEmpty) Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(tr('No customers found.'), style: const TextStyle(color: C.sub)))),
            for (final c in items)
              AppCard(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerScreen(c.id!))),
                child: Row(children: [
                  Avatar(initialsOf(c.name), size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text(c.phone, style: mono(11, C.sub)),
                    ]),
                  ),
                  Tag(tr('{n} orders', {'n': c.totalOrders})),
                ]),
              ),
            if (more) Center(child: loadingMore ? const CircularProgressIndicator() : TextButton(onPressed: loadMore, child: Text(tr('Load more')))),
          ]),
        ),
      );
}

class CustomerScreen extends StatelessWidget {
  final int id;
  const CustomerScreen(this.id, {super.key});

  @override
  Widget build(BuildContext context) => Loader<CustomerItem>(
        load: () => api.customer(id),
        builder: (context, c, reload) => Scaffold(
          appBar: AppBar(title: Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          body: ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
            AppCard(
              child: Column(children: [
                Row(children: [
                  Avatar(initialsOf(c.name), size: 60),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text(c.phone, style: mono(12, C.sub)),
                      const SizedBox(height: 4),
                      if (c.verified) Pill(tr('Verified Buyer'), C.secondary, dot: false),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: GhostButton(tr('Call'), icon: Icons.call, onPressed: () => callCustomer(context, c.phone))),
                  const SizedBox(width: 10),
                  Expanded(child: GhostButton(tr('Message'), icon: Icons.chat_outlined, onPressed: () => c.recent.isEmpty ? toast(context, tr('This customer has no orders to message about yet.')) : Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: c.recent.first.id, openChat: true))))),
                ]),
              ]),
            ),
            AppCard(
              child: Row(children: [
                _stat(n(c.totalOrders), tr('Orders')),
                _stat(money(c.totalSpent), tr('Total Spent')),
                _stat(n(c.returns), tr('Returns')),
              ]),
            ),
            if (c.area.isNotEmpty)
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [const Icon(Icons.location_on_outlined, size: 14, color: C.sub), const SizedBox(width: 4), Text(tr('DELIVERY ADDRESS'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: C.sub))]),
                  const SizedBox(height: 6),
                  Text(c.area),
                ]),
              ),
            SectionLabel(tr('Order History'), trailing: Text(tr('{n} Recent', {'n': c.recent.length}), style: const TextStyle(fontSize: 11, color: C.sub))),
            if (c.recent.isEmpty) AppCard(child: Text(tr('No orders yet.'), style: const TextStyle(color: C.sub))),
            if (c.recent.isNotEmpty)
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (final (i, o) in c.recent.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: C.line),
                    InkWell(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(o.id))),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('#${o.shortNumber} • ${placedAt(o.createdAt)}', style: mono(12, null, FontWeight.w600)),
                              Text(tr('{n} items ordered', {'n': o.itemsCount}), style: const TextStyle(fontSize: 12, color: C.sub)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Pill(o.label, o.color, dot: false),
                            Text(money(o.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          ]),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
          ]),
          bottomNavigationBar: BottomAction(children: [
            PrimaryButton(tr('Create Order for {name}', {'name': c.name.split(' ').first}), icon: Icons.add,
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CreateOrderScreen(customer: c)))),
          ]),
        ),
      );

  Widget _stat(String v, String l) => Expanded(
        child: Column(children: [
          Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(l, style: const TextStyle(fontSize: 11, color: C.sub)),
        ]),
      );
}
