import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:total_store/api.dart';
import 'package:total_store/i18n.dart';
import 'package:total_store/models.dart';
import 'package:total_store/screens/create_order.dart';
import 'package:total_store/screens/more.dart';

/// Runs [body] with every request answered by [answer].
Future<T> withServer<T>(Future<http.Response> Function(http.Request) answer, Future<T> Function() body) =>
    http.runWithClient(body, () => MockClient(answer));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Api api;
  setUp(() {
    lang.code = 'en';
    SharedPreferences.setMockInitialValues({'token': 't1', 'session': '{}', 'store': 1, 'language': 'bn', 'join_key': 'k'});
    api = Api()
      ..token = 't1'
      ..store = Store(1, 'Shop', true)
      ..deviceToken = 'phone';
  });

  Matcher fails(String message) => throwsA(isA<ApiException>().having((e) => e.message, 'message', message));

  test('an expired login is forgotten on the phone; language and join request stay', () async {
    await withServer((_) async => http.Response('{"message":"Unauthenticated."}', 401), () async {
      await expectLater(api.stats(), fails('Session expired. Please sign in again.'));
    });
    expect(api.loggedIn, isFalse);
    expect(api.store, isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), {'language', 'join_key'});
  });

  test('a late 401 for an older login keeps the new one', () async {
    await withServer((_) async {
      api.token = 't2'; // someone signed in while the request was on its way
      return http.Response('{}', 401);
    }, () => expectLater(api.stats(), throwsA(isA<ApiException>())));
    expect(api.token, 't2');
  });

  test('logout still ends the server session when removing the phone fails', () async {
    final paths = <String>[];
    await withServer((r) async {
      paths.add(r.url.path.split('/v1/mobile').last);
      return http.Response('{"message":"x"}', r.url.path.endsWith('/devices') ? 500 : 200);
    }, api.logout);
    expect(paths, ['/devices', '/auth/logout']);
    expect(api.loggedIn, isFalse);
  });

  test('deleting the account signs out only when the server agrees', () async {
    api.token = 't';
    await withServer((_) async => http.Response('{"errors":{"password":["Wrong password"]}}', 422), () => expectLater(api.deleteAccount('x'), fails('Wrong password')));
    expect(api.loggedIn, isTrue);
    await withServer((r) async {
      expect((r.method, r.url.path.split('/v1/mobile').last, r.body), ('DELETE', '/auth/account', '{"password":"right"}'));
      return http.Response('{"success":true,"erased_on":"2027-01-22"}', 200);
    }, () async => expect(await api.deleteAccount('right'), '2027-01-22'));
    expect(api.loggedIn, isFalse);
  });

  test('error answers become readable messages', () async {
    Future<void> check(int code, String body, String message) =>
        withServer((_) async => http.Response(body, code), () => expectLater(api.stats(), fails(message)));
    await check(422, '{"message":"m","errors":{"phone":["Bad phone"]}}', 'Bad phone');
    await check(422, '{"errors":{"phone":"Bad phone"}}', 'Bad phone');
    await check(500, '<html>oops</html>', 'Request failed (500)');
    await check(404, '{"message":""}', 'Request failed (404)');
    await check(200, '<html>Wi-Fi sign in</html>', 'Cannot reach the server. Check your connection.'); // hotel / café Wi-Fi
  });

  test('retrying an order reuses its idempotency key; a changed order gets a new one', () async {
    final keys = <String>[];
    Future<void> order(double fee) => withServer((r) async {
          keys.add(jsonDecode(r.body)['idempotency_key']);
          return http.Response('{"message":"slow"}', 504);
        }, () async {
          await expectLater(
            api.createOrder(customer: {'name': 'A', 'phone': '01700000000'}, lines: const [], shippingFee: fee, zone: 'z', bkash: false, attempt: 'a'),
            throwsA(isA<ApiException>()),
          );
        });
    await order(60);
    await order(60);
    await order(120);
    expect(keys[0], keys[1]);
    expect(keys[2], isNot(keys[0]));
  });

  test('delivery is free from the store\'s free-delivery amount up', () {
    expect(deliveryFee(60, 999, 1000), 60);
    expect(deliveryFee(60, 1000, 1000), 0);
    expect(deliveryFee(60, 5000, null), 60);
    expect(deliveryFee(60, 5000, 0), 60); // 0 means off, as on the server
  });

  test('standard zones keep their key in both languages, own zones their name', () {
    expect(zoneKey('Inside Dhaka'), 'inside_dhaka');
    expect(zoneKey('ঢাকার বাইরে'), 'outside_dhaka');
    expect(zoneKey('Chattogram'), 'Chattogram');
  });

  test('names with Bangla or emoji, and text containing "null", survive', () {
    expect(initialsOf('😀 shop'), '😀S');
    expect(initialsOf(''), '?');
    expect(CustomerItem({'id': 1, 'name': 'A', 'address': 'nullah road', 'city': null}).area, 'nullah road');
  });

  test('the version shown in the app is the one being built', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains(RegExp('^version: ${RegExp.escape(appVersion)}\\+', multiLine: true)));
  });
}
