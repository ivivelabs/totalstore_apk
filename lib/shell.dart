import 'package:flutter/material.dart';
import 'screens/catalog.dart';
import 'screens/home.dart';
import 'screens/more.dart';
import 'screens/chat.dart';
import 'screens/orders.dart';
import 'i18n.dart';
import 'notifier.dart';
import 'theme.dart';

/// Lets other tabs ask the Orders tab to open on a given filter (index into OrdersScreen.filters).
final ordersFilter = ValueNotifier<int?>(null);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  void go(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onNavigate: go),
      const OrdersScreen(),
      const CatalogScreen(),
      const MessagesScreen(),
      const MoreScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: C.line)),
          boxShadow: [BoxShadow(color: C.primary.withValues(alpha: .04), blurRadius: 12, offset: const Offset(0, -2))],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: ListenableBuilder(
              listenable: notifier,
              builder: (_, _) => Row(children: [
                _item(0, Icons.home_outlined, Icons.home_rounded, tr('Home')),
                _item(1, Icons.receipt_long_outlined, Icons.receipt_long, tr('Orders'), badge: notifier.toConfirm),
                _item(2, Icons.inventory_2_outlined, Icons.inventory_2, tr('Catalog')),
                _item(3, Icons.chat_bubble_outline, Icons.chat_bubble, tr('Messages'), badge: notifier.unreadChat),
                _item(4, Icons.more_horiz, Icons.more_horiz, tr('More')),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// A tab; the selected one sits in a brand-yellow pill. [badge] > 0 shows a red count
  /// (Orders: orders waiting for confirmation, Messages: unread customer messages).
  Widget _item(int i, IconData off, IconData on, String label, {int badge = 0}) {
    final sel = index == i;
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 56,
      height: 32,
      decoration: BoxDecoration(color: sel ? C.brand : Colors.transparent, borderRadius: BorderRadius.circular(16)),
      child: Icon(sel ? on : off, size: 21, color: sel ? C.primary : C.sub),
    );
    return Expanded(
      child: Semantics(
        button: true,
        selected: sel,
        label: badge > 0 ? '$label, ${n(badge)}' : label,
        child: InkWell(
          onTap: () {
            if (i == 1) notifier.refreshToConfirm();
            go(i);
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text(badge > 99 ? '${n(99)}+' : n(badge), style: const TextStyle(fontWeight: FontWeight.w700)),
              backgroundColor: C.red,
              offset: const Offset(2, -4),
              child: pill,
            ),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: sel ? C.text : C.sub)),
          ]),
        ),
      ),
    );
  }
}
