import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:total_store/models.dart';

// Real responses from the server's /settings/delivery and /settings/payments.
const _delivery = r'''{"zones":[{"label":"Inside Dhaka","fee":60},{"label":"Outside Dhaka","fee":120}],"free_shipping_threshold":null,"preferred_courier":"steadfast","auto_book":false,"couriers":[{"id":"steadfast","name":"Steadfast","connected":true},{"id":"pathao","name":"Pathao","connected":false},{"id":"redx","name":"RedX","connected":false}],"can_edit":true}''';
const _payments = r'''{"methods":[{"id":"cod","name":"Cash on Delivery","enabled":true,"can_toggle":true,"note":"Customers pay the rider in cash.","offered":true},{"id":"sslcommerz","name":"SSLCommerz (cards & mobile banking)","enabled":false,"can_toggle":false,"note":"Not set up. Add your SSLCommerz Store ID and password on the website under Payments.","offered":false},{"id":"bkash","name":"bKash","enabled":false,"can_toggle":true,"note":"Merchant account saved (sandbox \/ test mode).","offered":false},{"id":"bank_transfer","name":"Bank Transfer","enabled":false,"can_toggle":false,"note":"Not set up. Add your bank account on the website under Payments.","offered":false}],"offered":["cod"],"can_edit":true}''';

void main() {
  test('delivery settings parse', () {
    final d = DeliverySettings(jsonDecode(_delivery));
    expect(d.zones.map((z) => z.label), ['Inside Dhaka', 'Outside Dhaka']);
    expect(d.zones.first.fee, 60);
    expect(d.preferredCourier, 'steadfast');
    expect(d.couriers.where((c) => c.connected).map((c) => c.id), ['steadfast']);
    expect(d.freeShippingThreshold, isNull);
    expect(d.canEdit, isTrue);
  });

  test('payment settings parse', () {
    final p = PaymentSettings(jsonDecode(_payments));
    expect(p.methods.map((m) => m.id), ['cod', 'sslcommerz', 'bkash', 'bank_transfer']);
    expect(p.methods.first.offered, isTrue);
    expect(p.methods[2].canToggle, isTrue);
    expect(p.methods[1].canToggle, isFalse);
  });
}
