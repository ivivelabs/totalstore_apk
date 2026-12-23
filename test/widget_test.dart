import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:total_store/i18n.dart';
import 'package:total_store/main.dart';
import 'package:total_store/models.dart';
import 'package:total_store/screens/chat_templates.dart';

Map fx(String n) => jsonDecode(File('test/fixtures/$n.json').readAsStringSync());

void main() {
  setUp(() => lang.code = 'en'); // the app starts in Bangla

  test('models parse real API responses', () {
    expect(Stats(fx('stats')['data']).total, greaterThan(0));

    final orders = [for (final e in fx('orders')['data']) OrderSummary(e)];
    expect(orders, isNotEmpty);
    expect(orders.first.customerName, isNotEmpty);

    final o = OrderDetail(fx('order')['data']);
    expect(o.items, isNotEmpty);
    expect(o.timeline, isNotEmpty);
    expect(o.total, closeTo(o.subtotal + o.shippingFee - o.discount + o.tax, 0.01));

    expect([for (final e in fx('products')['data']) ProductItem(e)].first.price, greaterThan(0));
    expect(CustomerItem(fx('customer')['data']).name, isNotEmpty);
  });

  test('paid bKash order exposes the payer number and transaction id', () {
    final o = OrderDetail(fx('order_bkash')['data']);
    expect(o.payGateway, 'bkash');
    expect(o.payerNumber, '01619777283');
    expect(o.trxId, 'CKB7T4P9QX');
    expect(o.hasGatewayPayment, isTrue);
    expect(OrderDetail(fx('order')['data']).hasGatewayPayment, isFalse);
  });

  test('orders carry a WooCommerce status and the moves allowed from it', () {
    final o = OrderDetail(fx('order')['data']);
    expect(o.woo, Woo.processing);
    expect(o.next.map((n) => n.woo), [Woo.completed, Woo.onHold, Woo.cancelled, Woo.refunded]);
    expect(o.next.firstWhere((n) => n.woo == Woo.cancelled).destructive, isTrue);
    expect(Woo.fromRaw('packed'), Woo.processing);
    expect(Woo.fromRaw('submitted'), Woo.pending);
    expect(Woo.fromRaw('returned'), Woo.refunded);
    expect(Woo.cancelled.isFinal && Woo.refunded.isFinal && Woo.failed.isFinal, isTrue);
    expect(Stats(fx('stats')['data']).woo.keys, containsAll(['pending', 'processing', 'on-hold', 'completed']));
  });

  test('chat threads and messages parse', () {
    final threads = [for (final e in fx('threads')['data']) ChatThread(e)];
    expect(threads, isNotEmpty);
    expect(threads.first.customerName, isNotEmpty);
    final msgs = [for (final e in fx('chat')['data']['messages']) ChatMessage(e)];
    expect(msgs.first.mine, isFalse); // the customer wrote first
    expect(msgs.any((m) => m.photo != null && m.isPhotoOnly), isTrue);
    expect(msgs.last.mine, isTrue);
    expect(threads.first.unread, greaterThanOrEqualTo(0));
    expect(ChatUnread({'unread': 3, 'latest_id': 9, 'latest_order_id': 5, 'latest_name': 'Rafi', 'latest_body': 'hi'}).count, 3);
  });

  test('quick replies are filled in for the order', () {
    final o = OrderDetail(fx('order_chat')['data']);
    final replies = quickRepliesFor(o);
    expect(replies.map((r) => r.title), contains('Out for delivery'));
    expect(replies.every((r) => !r.text.contains('{')), isTrue); // no placeholder left behind
    expect(replies.firstWhere((r) => r.title == 'Order confirmed').text, contains(o.number));
  });

  test('money formats thousands', () {
    expect(money(1910), '৳1,910');
    expect(money(3421.04), '৳3,421.04');
  });

  testWidgets('shows login when signed out', (tester) async {
    SharedPreferences.setMockInitialValues({'language': 'en'});
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    expect(find.text('KenaBecha Seller'), findsOneWidget);
  });

  testWidgets('the language button on the login screen changes its text at once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('a@b.c'), findsOneWidget); // what was typed stays
  });
}
