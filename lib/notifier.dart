import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'i18n.dart';
import 'models.dart';
import 'push.dart';
import 'screens/order_detail.dart';
import 'screens/order_tracking.dart';
import 'theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// New-order alerts. While the app is running it polls the API for orders newer than the last one
/// it has seen and raises a system notification plus an in-app banner.
/// Alerts while the app is fully closed come from server push ([push]).
class Notifier extends ChangeNotifier {
  static const _interval = Duration(seconds: 20);
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _timer;
  int? _lastSeen;
  int? _storeId;

  /// Goes up on every start and stop, so work still waiting on the network for an earlier store gives up.
  int _run = 0;

  /// Orders that arrived since the merchant last looked (drives the bell badge).
  int unseen = 0;

  /// Orders waiting for the merchant to confirm (Pending payment). Drives the Orders tab badge:
  /// it goes up when an order comes in and down when one is confirmed or cancelled.
  int toConfirm = 0;

  /// Customer chat messages not opened yet (drives the Messages tab badge).
  int unreadChat = 0;
  int _lastChatId = -1;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
          iOS: DarwinInitializationSettings(),
          macOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (r) => _openPayload(r.payload),
      );
      // The app was closed and opened by tapping one of our notifications: go to that order.
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _openPayload(launch!.notificationResponse?.payload);
      // Chat gets its own channel so its sound and settings can be changed separately from new orders.
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(AndroidNotificationChannel('chat', tr('Customer messages'), description: tr('A customer wrote to you'), importance: Importance.high));
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {}
  }

  void _openPayload(String? payload) {
    final p = payload ?? '';
    final chat = p.startsWith('chat:');
    final id = int.tryParse(chat ? p.substring(5) : p);
    if (id != null) openOrderFromNotification(id, chat: chat);
  }

  /// Start watching the current store; call again when the store or login changes.
  Future<void> start() async {
    stop();
    final store = api.store;
    if (!api.loggedIn || store == null) return;
    final run = _run;
    _storeId = store.id;
    await init();
    await push.init();
    await push.register();
    int? seen;
    try {
      final p = await SharedPreferences.getInstance();
      seen = p.getInt('lastOrder_${store.id}');
    } catch (_) {}
    if (run != _run) return;
    _lastSeen = seen;
    // With push working, the server (and the system tray) announce orders that arrived while we were away.
    await _check(alert: !push.active);
    await refreshUnread();
    await refreshToConfirm();
    if (run != _run) return;
    _timer = Timer.periodic(_interval, (_) async {
      // In the background the server's push announces orders; don't spend the phone's battery and data on it.
      if (push.active && WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
      if (!push.active) await push.register(); // retry if the server was unreachable earlier
      await _check(alert: !push.active);
      await refreshUnread(alert: true);
      await refreshToConfirm();
    });
  }

  void stop() {
    _run++;
    _timer?.cancel();
    _timer = null;
    _lastSeen = null;
    unseen = 0;
    unreadChat = 0;
    toConfirm = 0;
    _lastChatId = -1;
    notifyListeners();
  }

  /// Re-counts orders waiting for confirmation (one tiny request: the list's total).
  Future<void> refreshToConfirm() async {
    if (!api.loggedIn || api.store == null) return;
    final run = _run;
    try {
      final total = (await api.orders(status: 'pending', perPage: 1)).meta['total'];
      if (run != _run) return;
      final n = total is int ? total : int.tryParse('$total') ?? 0;
      if (n != toConfirm) {
        toConfirm = n;
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Orders created from this app shouldn't alert the person who just created them.
  void markSeen(int orderId) {
    if (_lastSeen != null && orderId > _lastSeen!) _remember(orderId);
  }

  void clearUnseen() {
    if (unseen == 0) return;
    unseen = 0;
    notifyListeners();
  }

  Future<void> _remember(int id) async {
    _lastSeen = id;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('lastOrder_$_storeId', id);
    } catch (_) {}
  }

  /// Re-reads how many customer messages are unread. With [alert], a message newer than any seen before is announced
  /// (banner + system notification). The first read after sign-in only records where we are.
  Future<void> refreshUnread({bool alert = false}) async {
    if (!api.loggedIn || api.store == null) return;
    final run = _run;
    try {
      final u = await api.chatUnread();
      if (run != _run) return;
      final isNew = _lastChatId >= 0 && u.latestId > _lastChatId;
      if (u.latestId > _lastChatId) _lastChatId = u.latestId;
      if (u.count != unreadChat) {
        unreadChat = u.count;
        notifyListeners();
      }
      if (alert && isNew && u.count > 0) _alertChat(u);
    } catch (_) {}
  }

  void _alertChat(ChatUnread u) {
    final title = tr('Message from {name}', {'name': u.name});
    messengerKey.currentState?.showSnackBar(SnackBar(
      content: Text('$title — ${u.body}'),
      backgroundColor: C.primary,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: tr('OPEN'),
        textColor: Colors.white,
        onPressed: () => navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: u.latestOrderId, openChat: true))),
      ),
    ));
    if (!_ready) return;
    _plugin.show(
      id: 900000 + u.latestOrderId,
      title: title,
      body: u.body,
      payload: 'chat:${u.latestOrderId}',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails('chat', tr('Customer messages'), channelDescription: tr('A customer wrote to you'), importance: Importance.high, priority: Priority.high),
      ),
    );
  }

  /// A push arrived while the app is open: fetch the order and alert right away.
  Future<void> checkNow() => _check();

  Future<void> _check({bool alert = true}) async {
    if (!api.loggedIn || api.store?.id != _storeId) return;
    final run = _run;
    try {
      final last = _lastSeen;
      if (last == null) {
        // First run for this store: remember where we are, don't alert for old orders.
        final latest = (await api.orders(perPage: 1)).items;
        if (run != _run) return;
        await _remember(latest.isEmpty ? 0 : latest.first.id);
        return;
      }
      final all = (await api.orders(sinceId: last, perPage: 20)).items; // newest first
      if (run != _run) return;
      if (all.isEmpty) return;
      await _remember(all.first.id);
      final fresh = all.where((o) => o.woo == Woo.pending).toList();
      if (fresh.isEmpty) return;
      unseen += fresh.length;
      notifyListeners();
      if (alert) _alert(fresh);
    } catch (_) {
      // Offline or server down: try again on the next tick.
    }
  }

  void _alert(List<OrderSummary> fresh) {
    final one = fresh.length == 1 ? fresh.first : null;
    final title = one == null ? tr('{n} new orders', {'n': fresh.length}) : tr('New order #{number}', {'number': one.shortNumber});
    final body = one == null ? fresh.map((o) => o.customerName).join(', ') : '${one.customerName} · ${money(one.total)} · ${tr('{n} items', {'n': one.itemsCount})}';

    messengerKey.currentState?.showSnackBar(SnackBar(
      content: Text('$title — $body'),
      backgroundColor: C.primary,
      duration: const Duration(seconds: 6),
      action: one == null
          ? null
          : SnackBarAction(
              label: tr('VIEW'),
              textColor: Colors.white,
              onPressed: () => navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => OrderDetailScreen(one.id))),
            ),
    ));

    if (!_ready) return;
    _plugin.show(
      id: one?.id ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      payload: one == null ? null : '${one.id}',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'new_orders',
          tr('New orders'),
          channelDescription: tr('Alerts when a customer places a new order'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

final notifier = Notifier();

/// Opens the order (or its chat) a notification is about. Switches to the right store first when the
/// alert is for another store this person works in, and waits until the app's screens are ready.
Future<void> openOrderFromNotification(int orderId, {bool chat = false, int? tenantId}) async {
  if (!api.loggedIn) return;
  if (tenantId != null && api.store?.id != tenantId) {
    final target = api.stores.where((s) => s.id == tenantId).firstOrNull;
    if (target == null) return; // signed out of that store since
    await api.selectStore(target);
  }
  void open() => navigatorKey.currentState?.push(MaterialPageRoute(
        builder: (_) => chat ? OrderTrackingScreen(orderId: orderId, openChat: true) : OrderDetailScreen(orderId),
      ));
  // At launch, or right after a store switch, the navigator may not be built yet: open after the next frame.
  if (navigatorKey.currentState == null || tenantId != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => open());
  } else {
    open();
  }
}
