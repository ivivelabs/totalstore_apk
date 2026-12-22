import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/bn_core.dart';
import 'l10n/bn_orders.dart';
import 'l10n/bn_catalog.dart';
import 'l10n/bn_more.dart';

/// The app's language: Bangla by default, English on request. Saved on the phone.
class Lang extends ChangeNotifier {
  String code = 'bn';
  static const _key = 'language';

  bool get isBangla => code == 'bn';
  Locale get locale => Locale(code);

  Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved == 'en' || saved == 'bn') code = saved!;
    } catch (_) {}
  }

  Future<void> set(String value) async {
    if (value == code || (value != 'en' && value != 'bn')) return;
    code = value;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(_key, value);
    } catch (_) {}
  }
}

final lang = Lang();

/// Every English text in the app with its Bangla, merged from the per-area files in lib/l10n/.
final Map<String, String> _bn = {...bnCore, ...bnOrders, ...bnCatalog, ...bnMore};

/// Translates [en] into the app's language. Placeholders are written `{name}` in both languages:
/// tr('Switch store ({n})', {'n': 3}). Text with no Bangla entry stays English.
String tr(String en, [Map<String, Object?> args = const {}]) {
  final bn = lang.isBangla ? _bn[en] : null;
  // Numbers written into the Bangla text itself ("ধাপ 4", "৳0") show in Bangla digits too.
  var s = bn == null ? en : n(bn);
  // Numbers passed as numbers (counts, amounts) show in Bangla digits; text args (order numbers, phones) stay as they are.
  args.forEach((k, v) => s = s.replaceAll('{$k}', v is num ? n(v) : '$v'));
  return s;
}

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

/// [v] with its digits in the app's language: ১২৩ in Bangla, 123 in English. Use it for amounts, counts,
/// percentages, dates and times. Leave phone numbers, order numbers, SKUs and codes as they are (people copy them).
String n(Object? v) {
  final s = '${v ?? ''}';
  if (!lang.isBangla) return s;
  return s.replaceAllMapped(RegExp(r'[0-9]'), (m) => _bnDigits[m[0]!.codeUnitAt(0) - 48]);
}

/// Opens the English / বাংলা picker.
void showLanguagePicker(BuildContext context) => showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (code, label) in const [('bn', 'বাংলা'), ('en', 'English')])
            ListTile(
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: lang.code == code ? const Icon(Icons.check_circle, color: Colors.green) : null,
              onTap: () {
                Navigator.pop(sheet);
                lang.set(code);
              },
            ),
        ]),
      ),
    );
