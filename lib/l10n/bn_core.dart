/// Bangla for the app's core screens (see lib/i18n.dart).
const Map<String, String> bnCore = {
  // Server / network errors (api.dart)
  'Cannot reach the server. Check your connection.': 'সার্ভারে কানেক্ট হচ্ছে না। ইন্টারনেট কানেকশন চেক করুন।',
  'Could not upload the photo ({code})': 'ছবি আপলোড করা যায়নি ({code})',
  'The server took too long to respond.': 'সার্ভার থেকে উত্তর আসতে দেরি হচ্ছে।',
  'Session expired. Please sign in again.': 'সেশন শেষ হয়ে গেছে। আবার লগ ইন করুন।',
  'Request failed ({code})': 'কাজটি হয়নি ({code})',
  'Could not get the photo. Check that the app may use the camera and photos.': 'ছবিটি নেওয়া যায়নি। অ্যাপকে ক্যামেরা ও ছবি ব্যবহারের অনুমতি দেওয়া আছে কি না দেখুন।',
  'Could not open {link}': '{link} খোলা যায়নি',
  'Upload failed': 'আপলোড হয়নি',
  'Upload took too long. Try fewer or smaller photos.': 'আপলোডে অনেক সময় লাগছে। কম বা ছোট ছবি দিয়ে চেষ্টা করুন।',
  'Could not save product ({code})': 'পণ্য সেভ করা যায়নি ({code})',

  // Dates (models.dart)
  'Jan': 'জানু',
  'Feb': 'ফেব্রু',
  'Mar': 'মার্চ',
  'Apr': 'এপ্রি',
  'May': 'মে',
  'Jun': 'জুন',
  'Jul': 'জুলাই',
  'Aug': 'আগ',
  'Sep': 'সেপ্টে',
  'Oct': 'অক্টো',
  'Nov': 'নভে',
  'Dec': 'ডিসে',
  'Today at {time}': 'আজ {time}',

  // Call outcomes (models.dart)
  'Confirmed the order': 'অর্ডার কনফার্ম করেছেন',
  'Answered': 'কল ধরেছেন',
  'No answer': 'কল ধরেননি',
  'Busy': 'ব্যস্ত',
  'Phone off / unreachable': 'ফোন বন্ধ / পাওয়া যাচ্ছে না',
  'Asked to call back': 'পরে কল করতে বলেছেন',
  'Wrong number': 'ভুল নম্বর',
  'Wants to cancel': 'ক্যানসেল করতে চান',

  // Order statuses (models.dart)
  'Pending payment': 'পেমেন্ট বাকি',
  'Waiting for payment or your confirmation': 'পেমেন্ট বা আপনার কনফার্মের অপেক্ষায়',
  'Processing': 'প্রসেসিং',
  'Payment received. Pack, ship and deliver': 'পেমেন্ট পাওয়া গেছে। প্যাক করে ডেলিভারি দিন',
  'On hold': 'হোল্ডে আছে',
  'Paused until payment or stock is sorted out': 'পেমেন্ট বা স্টক ঠিক না হওয়া পর্যন্ত হোল্ডে আছে',
  'Completed': 'সম্পন্ন',
  'Delivered to the customer': 'কাস্টমারের কাছে ডেলিভারি হয়েছে',
  'Cancelled': 'ক্যানসেল হয়েছে',
  'Stopped. Stock was put back': 'অর্ডার ক্যানসেল। স্টক ফেরত গেছে',
  'Refunded': 'রিফান্ড হয়েছে',
  'Money returned. Stock was put back': 'টাকা ফেরত দেওয়া হয়েছে। স্টক ফেরত গেছে',
  'Failed': 'ফেইল হয়েছে',
  'Payment failed. Stock was put back': 'পেমেন্ট হয়নি। স্টক ফেরত গেছে',
  'New': 'নতুন',
  'Preparing': 'রেডি হচ্ছে',
  'Ready to Ship': 'পাঠানোর জন্য রেডি',
  'Shipped': 'পাঠানো হয়েছে',
  'Delivered': 'ডেলিভারি হয়েছে',
  'Returned': 'রিটার্ন হয়েছে',
  'Guest': 'গেস্ট',
  'Customer': 'কাস্টমার',
  'A customer': 'একজন কাস্টমার',

  // Notifications (notifier.dart)
  'Customer messages': 'কাস্টমারের মেসেজ',
  'A customer wrote to you': 'একজন কাস্টমার আপনাকে মেসেজ দিয়েছেন',
  'Message from {name}': '{name}-এর মেসেজ',
  'OPEN': 'খুলুন',
  '{n} new orders': '{n}টি নতুন অর্ডার',
  'New order #{number}': 'নতুন অর্ডার #{number}',
  '{n} items': '{n}টি আইটেম',
  'VIEW': 'দেখুন',
  'New orders': 'নতুন অর্ডার',
  'Alerts when a customer places a new order': 'কাস্টমার নতুন অর্ডার দিলে নোটিফিকেশন আসবে',

  // Bottom tabs (shell.dart)
  'Home': 'হোম',
  'Orders': 'অর্ডার',
  'Catalog': 'পণ্য',
  'Messages': 'মেসেজ',
  'More': 'আরও',

  // Calls and WhatsApp (contact.dart)
  'This customer has no phone number.': 'এই কাস্টমারের কোনো ফোন নম্বর নেই।',
  'Cannot place calls on this device. Number {number} copied.': 'এই ডিভাইস থেকে কল করা যায় না। নম্বর {number} কপি করা হয়েছে।',
  'Could not open WhatsApp.': 'WhatsApp খোলা যায়নি।',

  // Payments (pay_badge.dart)
  'Cash on Delivery': 'ক্যাশ অন ডেলিভারি',
  'Online payment': 'অনলাইন পেমেন্ট',
  'Paid with {method}': '{method} দিয়ে পেমেন্ট হয়েছে',
  'Customer pays cash on delivery': 'কাস্টমার ডেলিভারির সময় ক্যাশ দেবেন',
  'Waiting for {method} payment': '{method} পেমেন্টের অপেক্ষায়',
  '{method} payment not received': '{method} পেমেন্ট পাওয়া যায়নি',

  // Shared widgets (widgets.dart)
  'Retry': 'আবার চেষ্টা করুন',
  '{label} copied': '{label} কপি করা হয়েছে',
  'Switch store': 'স্টোর বদলান',
};
