import '../api.dart';
import '../models.dart';

/// A ready-made message the merchant can drop into the composer and edit before sending.
class QuickReply {
  final String title, text;
  const QuickReply(this.title, this.text);
}

/// Quick replies for this order, with the customer's name, order number, total, address and bKash link filled in.
/// The payment-link reply only appears while the order is waiting for a bKash payment.
List<QuickReply> quickRepliesFor(OrderDetail o) {
  String fill(String t) => t
      .replaceAll('{name}', o.customerName.split(' ').first)
      .replaceAll('{order}', o.number)
      .replaceAll('{total}', money(o.total))
      .replaceAll('{address}', o.area.isEmpty ? 'your address' : o.area)
      .replaceAll('{link}', o.paymentLink)
      .replaceAll('{store}', api.store?.name ?? 'our store');

  final cod = o.paymentMethod == 'cod' && o.paymentStatus != 'paid';
  return [
    if (o.bkashAwaiting && o.paymentLink.isNotEmpty)
      QuickReply('Pay with bKash', fill('Hello {name}, please pay {total} for order #{order} with bKash: {link} . It confirms automatically once paid.')),
    QuickReply('Order confirmed', fill('Hello {name}, your order #{order} is confirmed. We will prepare it right away.')),
    QuickReply('Confirm address', fill('Hello {name}, can you confirm your delivery address: {address}?')),
    QuickReply('Best time to deliver?', fill('Hello {name}, when is a good time to deliver your order #{order}?')),
    QuickReply('Out for delivery', fill(cod ? 'Your order #{order} is out for delivery today. Please keep {total} ready.' : 'Your order #{order} is out for delivery today.')),
    QuickReply('Delivered, thank you', fill('Your order #{order} was delivered. Thank you for shopping with {store}!')),
    QuickReply('Sorry for the delay', fill('Sorry for the delay with your order #{order}. We are on it and will update you shortly.')),
  ];
}
