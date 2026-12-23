import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';
import 'models.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// Session + HTTP client for the KenaBecha (TotalShop) mobile API (`/api/v1/mobile`).
/// The backend is the single source of truth; nothing is cached locally
/// except the login token and the selected store.
class Api extends ChangeNotifier {
  /// The live KenaBecha server. For a local test build pass your computer's address:
  /// flutter build apk --dart-define=API_URL=http://192.168.3.179:8000/api/v1/mobile
  static const baseUrl = String.fromEnvironment('API_URL', defaultValue: 'https://app.kenabecha.store/api/v1/mobile');

  String? token;
  User? user;
  Store? store;
  List<Store> stores = [];
  bool ready = false;

  /// Firebase token of this phone, set once push is registered (removed again on logout).
  String? deviceToken;

  bool get loggedIn => token != null;

  Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      token = p.getString('token');
      final s = p.getString('session');
      if (s != null) {
        final j = jsonDecode(s);
        user = User.fromJson(j['user']);
        stores = [for (final e in j['stores']) Store.fromJson(e)];
        final sid = p.getInt('store');
        store = stores.where((e) => e.id == sid).firstOrNull;
      }
    } catch (_) {
      token = null;
    }
    ready = true;
    notifyListeners();
    if (token != null) _refreshSession();
  }

  /// Re-reads the account so a stale saved session (e.g. changed store access) is corrected.
  Future<void> _refreshSession() async {
    try {
      final r = await _req('GET', '/auth/me');
      user = User.fromJson(r['user']);
      stores = [for (final e in r['tenants']) Store.fromJson(e)];
      if (store == null || !stores.any((s) => s.id == store!.id)) store = stores.length == 1 ? stores.first : null;
      await _save({'user': r['user'], 'stores': r['tenants']});
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save(Map? session) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (token == null) {
        // The phone's language, a join request waiting for approval, and whether the install referrer was
        // read outlive a logout; the account's data doesn't.
        final keep = {for (final k in p.getKeys().where((k) => k == 'language' || k.startsWith('join_'))) k: p.get(k)};
        await p.clear();
        for (final e in keep.entries) {
          final v = e.value;
          if (v is String) await p.setString(e.key, v);
          if (v is bool) await p.setBool(e.key, v);
        }
        return;
      }
      await p.setString('token', token!);
      if (session != null) await p.setString('session', jsonEncode(session));
      store == null ? await p.remove('store') : await p.setInt('store', store!.id);
    } catch (_) {}
  }

  Future<void> login(String email, String password) async {
    final r = await _req('POST', '/auth/login', body: {'email': email, 'password': password, 'device_name': 'flutter'}, auth: false);
    await _loginWith(r);
  }

  /// Signs in with a login-shaped response ({token, user, tenants}). With one store it is selected; with
  /// several, the one named [prefer] is selected if exactly one matches, otherwise the store picker shows.
  Future<void> _loginWith(dynamic r, {String? prefer}) async {
    token = r['token'];
    user = User.fromJson(r['user']);
    stores = [for (final e in r['tenants']) Store.fromJson(e)];
    final named = prefer == null ? const <Store>[] : stores.where((s) => s.name == prefer).toList();
    store = stores.length == 1 ? stores.first : (named.length == 1 ? named.first : null);
    await _save({'user': r['user'], 'stores': r['tenants']});
    notifyListeners();
  }

  // Joining a store by invite link (no account yet, so no auth token).
  String _seg(String s) => Uri.encodeComponent(s);

  /// The store an invite link is for: {store: {name, logo_url}, role}. 404 when the link is invalid or turned off.
  Future<Map> joinInvite(String token) async => await _req('GET', '/join/${_seg(token)}', auth: false) as Map;

  /// Asks to join; returns {key, status, store}. Keep the key to check the request later.
  Future<Map> sendJoinRequest(String token, String name, String phone) async =>
      await _req('POST', '/join/${_seg(token)}', body: {'name': name, 'phone': phone}, auth: false) as Map;

  /// {status: pending|approved|rejected|registered, store, name, phone}. 404 when the key is unknown.
  Future<Map> joinStatus(String key) async => await _req('GET', '/join-requests/${_seg(key)}', auth: false) as Map;

  /// Creates the account for an approved request and signs in to the store, like [login].
  Future<void> registerJoined(String key, {required String name, required String email, required String password, String? storeName}) async {
    final r = await _req('POST', '/join-requests/${_seg(key)}/register',
        body: {'name': name, 'email': email, 'password': password, 'device_name': 'flutter'}, auth: false);
    await _loginWith(r, prefer: storeName);
  }

  /// Saves the account returned by a profile change, keeping the stores as they are.
  Future<void> _setUser(dynamic r) async {
    user = User.fromJson(r['user']);
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString('session');
      if (s != null) await p.setString('session', jsonEncode({...jsonDecode(s), 'user': r['user']}));
    } catch (_) {}
    notifyListeners();
  }

  Future<void> updateName(String name) async => _setUser(await _req('PATCH', '/auth/profile', body: {'name': name}));

  Future<void> removeAvatar() async => _setUser(await _req('DELETE', '/auth/avatar'));

  /// Uploads a new profile photo (replaces the old one).
  Future<void> uploadAvatar(List<int> bytes, String filename) async =>
      _setUser(await _upload('/auth/avatar', {}, [('photo', bytes, filename)], failed: 'Could not upload the photo ({code})'));

  Future<void> selectStore(Store s) async {
    store = s;
    await _save(null);
    notifyListeners();
  }

  Future<void> registerDevice(String fcmToken) async {
    await _req('POST', '/devices', body: {'token': fcmToken, 'platform': defaultTargetPlatform.name.toLowerCase()});
    deviceToken = fcmToken;
  }

  Future<void> logout() async {
    // Best effort, each on its own: offline or not, the person is signed out of this phone.
    try {
      if (deviceToken != null) await _req('DELETE', '/devices', body: {'token': deviceToken}).timeout(const Duration(seconds: 5));
    } catch (_) {}
    try {
      if (loggedIn) await _req('POST', '/auth/logout').timeout(const Duration(seconds: 5));
    } catch (_) {}
    await _signOut();
  }

  /// Closes the account and the stores it owns, then signs out. Returns the day everything is erased.
  Future<String> deleteAccount(String password) async {
    final j = await _req('DELETE', '/auth/account', body: {'password': password});
    await _signOut();
    return '${j['erased_on']}';
  }

  /// Forgets the account on this phone and shows the sign-in screen.
  Future<void> _signOut() async {
    deviceToken = null;
    token = null;
    user = null;
    store = null;
    stores = [];
    await _save(null);
    notifyListeners();
  }

  Future<dynamic> _req(String method, String path, {Map<String, String>? query, Map? body, bool auth = true}) async {
    final sentToken = token;
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query?..removeWhere((_, v) => v.isEmpty));
    final headers = {
      'Accept': 'application/json',
      'Accept-Language': lang.code,
      'Content-Type': 'application/json',
      if (auth && token != null) 'Authorization': 'Bearer $token',
      if (auth && store != null) 'X-Tenant-ID': '${store!.id}',
    };
    http.Response res;
    try {
      final enc = body == null ? null : jsonEncode(body);
      res = await switch (method) {
        'POST' => http.post(uri, headers: headers, body: enc),
        'PUT' => http.put(uri, headers: headers, body: enc),
        'PATCH' => http.patch(uri, headers: headers, body: enc),
        'DELETE' => http.delete(uri, headers: headers, body: enc),
        _ => http.get(uri, headers: headers),
      }
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw ApiException(tr('The server took too long to respond.'));
    } catch (_) {
      throw ApiException(tr('Cannot reach the server. Check your connection.'));
    }
    return _read(res, auth ? sentToken : null, 'Request failed ({code})');
  }

  /// The response's JSON, or an [ApiException] with the server's message. [sentToken] is the login the request
  /// was sent with (null for requests without one); [failed] is shown when the server gives no message.
  Future<dynamic> _read(http.Response res, String? sentToken, String failed) async {
    dynamic j;
    var readable = true;
    try {
      if (res.body.isNotEmpty) j = jsonDecode(res.body);
    } catch (_) {
      readable = false;
    }
    if (res.statusCode == 401 && sentToken != null) {
      // A late answer for an older login must not sign out the person who has signed in since.
      if (sentToken == token) await _signOut();
      throw ApiException(tr('Session expired. Please sign in again.'), 401);
    }
    if (res.statusCode >= 400) {
      final errs = j is Map ? j['errors'] : null;
      final e = errs is Map && errs.isNotEmpty ? errs.values.first : null;
      final message = '${(e is List ? e.firstOrNull : e) ?? (j is Map ? j['message'] : null) ?? ''}';
      throw ApiException(message.isEmpty ? tr(failed, {'code': res.statusCode}) : message, res.statusCode);
    }
    // A 200 that isn't JSON is not our server: usually a Wi-Fi sign-in page.
    if (!readable) throw ApiException(tr('Cannot reach the server. Check your connection.'));
    return j;
  }

  Future<Stats> stats() async => Stats((await _req('GET', '/orders/stats'))['data']);

  Paged<T> _page<T>(dynamic r, T Function(Map) f) =>
      Paged([for (final e in r['data']) f(e)], (r['meta']['current_page'] as int) < (r['meta']['last_page'] as int), r['meta']);

  Future<Paged<OrderSummary>> orders({String status = '', String search = '', int page = 1, int perPage = 20, String range = '', int? sinceId}) async =>
      _page(await _req('GET', '/orders', query: {'status': status, 'search': search, 'page': '$page', 'per_page': '$perPage', 'date_range': range, 'since_id': sinceId == null ? '' : '$sinceId'}), OrderSummary.new);

  Future<OrderDetail> order(int id) async => OrderDetail((await _req('GET', '/orders/$id'))['data']);

  // Courier booking (Steadfast, Pathao, RedX)
  Future<CourierOptions> courierOptions(int orderId) async => CourierOptions((await _req('GET', '/orders/$orderId/courier'))['data']);
  Future<List<Place>> courierLocations(String provider, String level, {int? parent}) async =>
      [for (final e in (await _req('GET', '/courier/locations', query: {'provider': provider, 'level': level, 'parent': parent == null ? '' : '$parent'}))['data']) Place(e)];
  /// Books the parcel; returns the courier's message (e.g. "Booked with Pathao. Consignment DS…").
  Future<String> sendToCourier(int orderId, String provider, {double? weight, String? note, int? city, int? zone, int? area, Place? redxArea}) async =>
      '${(await _req('POST', '/orders/$orderId/courier', body: {
        'provider': provider,
        'weight': ?weight,
        if (note != null && note.isNotEmpty) 'note': note,
        'recipient_city': ?city,
        'recipient_zone': ?zone,
        'recipient_area': ?area,
        if (redxArea != null) ...{'delivery_area_id': redxArea.id, 'delivery_area': redxArea.name},
      }))['message']}';
  // Store settings (More → Delivery Settings / Payment Methods)
  Future<DeliverySettings> deliverySettings() async => DeliverySettings((await _req('GET', '/settings/delivery'))['data']);
  Future<DeliverySettings> saveDeliverySettings({required List<({String label, double fee})> zones, double? freeShippingThreshold, String? preferredCourier, required bool autoBook}) async =>
      DeliverySettings((await _req('PUT', '/settings/delivery', body: {
        'zones': [for (final z in zones) {'label': z.label, 'fee': z.fee}],
        'free_shipping_threshold': freeShippingThreshold,
        'preferred_courier': ?preferredCourier,
        'auto_book': autoBook,
      }))['data']);
  Future<PaymentSettings> paymentSettings() async => PaymentSettings((await _req('GET', '/settings/payments'))['data']);
  Future<PaymentSettings> setPaymentMethod(String method, bool enabled) async =>
      PaymentSettings((await _req('PUT', '/settings/payments', body: {'method': method, 'enabled': enabled}))['data']);

  Future<String> syncCourier(int orderId) async => '${(await _req('POST', '/orders/$orderId/courier/sync'))['message']}';
  Future<String> cancelCourier(int orderId) async => '${(await _req('POST', '/orders/$orderId/courier/cancel'))['message']}';

  /// [status] is a WooCommerce slug (processing, on-hold, completed, cancelled, refunded, failed) or the
  /// warehouse steps inside Processing: packed, shipped. The server enforces which moves are allowed.
  Future<void> updateStatus(int id, String status, {String? notes}) =>
      _req('PUT', '/orders/$id/status', body: {'status': status, if (notes != null && notes.isNotEmpty) 'notes': notes});

  Future<List<ChatThread>> chatThreads() async => [for (final e in (await _req('GET', '/messages/threads'))['data']) ChatThread(e)];

  Future<ChatUnread> chatUnread() async => ChatUnread((await _req('GET', '/messages/unread'))['data']);

  /// Opening a conversation marks the customer's messages as read on the server.
  Future<List<ChatMessage>> chatMessages(int orderId) async =>
      [for (final e in (await _req('GET', '/orders/$orderId/messages'))['data']['messages']) ChatMessage(e)];

  /// [channel]: chat (the customer's order page, supports a photo), sms (sent by the server), whatsapp (opened by the
  /// app, logged here), note (a customer reply typed in). [incoming] logs a customer reply.
  Future<ChatMessage> sendChat(int orderId, String body,
      {String channel = 'sms', bool incoming = false, List<int>? photo, String photoName = 'photo.jpg'}) async {
    if (photo == null) {
      return ChatMessage((await _req('POST', '/orders/$orderId/messages', body: {'body': body, 'channel': channel, 'direction': incoming ? 'in' : 'out'}))['data']);
    }
    final r = await _upload('/orders/$orderId/messages', {'body': body, 'channel': channel, 'direction': 'out'}, [('image', photo, photoName)], failed: 'Upload failed');
    return ChatMessage(r['data']);
  }

  /// Headers for loading private files (chat photos) with Image.network.
  Map<String, String> get authHeaders => {
        'Accept': 'application/json',
        'Accept-Language': lang.code,
        if (token != null) 'Authorization': 'Bearer $token',
        if (store != null) 'X-Tenant-ID': '${store!.id}',
      };

  String photoUrl(String path) => '$baseUrl/$path';

  /// Products for sale; [all] also lists drafts (the catalog screen, where products are managed).
  Future<Paged<ProductItem>> products({String search = '', int page = 1, int? category, bool all = false}) async =>
      _page(await _req('GET', '/products', query: {'search': search, 'page': '$page', 'category_id': category == null ? '' : '$category', 'status': all ? 'all' : ''}), ProductItem.new);

  Future<ProductDetail> product(int id) async => ProductDetail((await _req('GET', '/products/$id'))['data']);

  /// Edits a product. Only the fields given change. [keepImageIds] are the current photos to keep, in order;
  /// [photos] are new ones added after them. Leave both null to keep the photos as they are.
  Future<ProductDetail> updateProduct(
    int id, {
    String? title,
    double? price,
    double? salePrice,
    bool clearSalePrice = false,
    String? sku,
    int? stock,
    String? description,
    bool? publish,
    List<int>? categoryIds,
    List<int>? keepImageIds,
    List<(List<int>, String)> photos = const [],
  }) async =>
      ProductDetail(await _multipart('/products/$id', {
        'title': ?title,
        if (price != null) 'price': '$price',
        if (salePrice != null) 'sale_price': '$salePrice',
        if (clearSalePrice && salePrice == null) 'sale_price': '',
        'sku': ?sku,
        if (stock != null) 'stock_qty': '$stock',
        'description': ?description,
        if (publish != null) 'status': publish ? 'active' : 'draft',
        if (categoryIds != null && categoryIds.isEmpty) 'category_ids': '',
        for (var i = 0; i < (categoryIds?.length ?? 0); i++) 'category_ids[$i]': '${categoryIds![i]}',
        for (var i = 0; i < (keepImageIds?.length ?? 0); i++) 'keep_image_ids[$i]': '${keepImageIds![i]}',
      }, photos, keepNoPhotos: keepImageIds != null && keepImageIds.isEmpty));

  Future<void> deleteProduct(int id) => _req('DELETE', '/products/$id');

  /// Creates a product in the selected store. [photos] are (bytes, filename) pairs, first one is the cover.
  Future<ProductItem> createProduct({
    required String title,
    required double price,
    double? salePrice,
    String sku = '',
    int stock = 0,
    String description = '',
    bool publish = true,
    List<int> categoryIds = const [],
    List<(List<int>, String)> photos = const [],
  }) async =>
      ProductItem(await _multipart('/products', {
        'title': title,
        'price': '$price',
        if (salePrice != null) 'sale_price': '$salePrice',
        if (sku.isNotEmpty) 'sku': sku,
        'stock_qty': '$stock',
        if (description.isNotEmpty) 'description': description,
        'status': publish ? 'active' : 'draft',
        for (var i = 0; i < categoryIds.length; i++) 'category_ids[$i]': '${categoryIds[i]}',
      }, photos));

  /// POSTs [fields] and the product's [photos], and returns the response's data.
  Future<dynamic> _multipart(String path, Map<String, String> fields, List<(List<int>, String)> photos, {bool keepNoPhotos = false}) async => (await _upload(
        path,
        {...fields, if (keepNoPhotos) 'keep_image_ids': ''},
        [for (final (bytes, name) in photos) ('images[]', bytes, name)],
        failed: 'Could not save product ({code})',
      ))['data'];

  /// POSTs [fields] and [files] (field, bytes, filename) as one multipart request and returns the response.
  Future<dynamic> _upload(String path, Map<String, String> fields, List<(String, List<int>, String)> files, {required String failed}) async {
    final sentToken = token;
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers.addAll(authHeaders)
      ..fields.addAll(fields)
      ..files.addAll([for (final (field, bytes, name) in files) http.MultipartFile.fromBytes(field, bytes, filename: name)]);
    http.Response res;
    try {
      res = await (() async => http.Response.fromStream(await req.send()))().timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw ApiException(tr('Upload took too long. Try fewer or smaller photos.'));
    } catch (_) {
      throw ApiException(tr('Cannot reach the server. Check your connection.'));
    }
    return _read(res, sentToken, failed);
  }

  Future<List<ProdCategory>> categories() async => [for (final e in (await _req('GET', '/categories'))['data']) ProdCategory(e)];

  Future<ProdCategory> createCategory(String name, {int? parentId}) async =>
      ProdCategory((await _req('POST', '/categories', body: {'name': name, 'parent_id': ?parentId}))['data']);

  Future<ProdCategory> renameCategory(int id, String name) async => ProdCategory((await _req('PUT', '/categories/$id', body: {'name': name}))['data']);

  /// Its products stay; they just leave this category.
  Future<void> deleteCategory(int id) => _req('DELETE', '/categories/$id');

  /// Records a call to the customer and how it went; it shows in the order's history.
  Future<CallLog> logCall(int orderId, String outcome, {String note = '', String phone = ''}) async =>
      CallLog((await _req('POST', '/orders/$orderId/calls', body: {'outcome': outcome, if (note.isNotEmpty) 'note': note, if (phone.isNotEmpty) 'phone': phone}))['data']);

  Future<Paged<CustomerItem>> customers({String search = '', int page = 1}) async =>
      _page(await _req('GET', '/customers', query: {'search': search, 'page': '$page'}), CustomerItem.new);

  Future<CustomerItem> customer(int id) async => CustomerItem((await _req('GET', '/customers/$id'))['data']);

  /// [attempt] identifies one Create Order screen, so a retry of the same order isn't created twice.
  Future<OrderDetail> createOrder({
    required Map customer,
    required List<CartLine> lines,
    required double shippingFee,
    required String zone,
    required bool bkash,
    required String attempt,
    String? notes,
  }) async {
    final body = {
      'customer': customer,
      'items': [
        for (final l in lines) {'product_id': l.product.id, 'product_name': l.product.title, 'price': l.product.price, 'quantity': l.qty}
      ],
      'shipping_fee': shippingFee,
      'shipping_zone': zone,
      'shipping_address': customer['address'],
      'shipping_city': customer['city'],
      // bKash orders stay unpaid: the customer gets a payment link by SMS and the order confirms itself when paid.
      'payment_method': bkash ? 'bkash' : 'cod',
      'payment_status': 'pending',
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    };
    // Sending the same order again (after a timeout) returns the first one instead of creating a second.
    final r = await _req('POST', '/orders', body: {...body, 'idempotency_key': '$attempt-${jsonEncode(body).hashCode}'});
    return OrderDetail(r['data']);
  }
}

final api = Api();
