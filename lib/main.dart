import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'i18n.dart';
import 'notifier.dart';
import 'screens/login.dart';
import 'shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Read the saved language first so the first screen already shows in it.
  await lang.load();
  runApp(const MerchantApp());
}

class MerchantApp extends StatefulWidget {
  const MerchantApp({super.key});
  @override
  State<MerchantApp> createState() => _MerchantAppState();
}

class _MerchantAppState extends State<MerchantApp> {
  @override
  void initState() {
    super.initState();
    api.restore();
    api.addListener(_sync);
  }

  int? _watching;

  /// Start/stop new-order alerts whenever the login or selected store changes.
  void _sync() {
    final id = api.loggedIn ? api.store?.id : null;
    if (id == _watching) return;
    _watching = id;
    id == null ? notifier.stop() : notifier.start();
  }

  @override
  // Rebuilt when the language changes, so every screen redraws in the new language.
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lang,
        builder: (_, _) => MaterialApp(
          // The name in the phone's recent-apps list, like the one under the icon.
          title: 'কেনাবেচা',
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: messengerKey,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: lang.locale,
          supportedLocales: const [Locale('bn'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: ListenableBuilder(
            listenable: api,
            builder: (_, _) {
              if (!api.ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
              if (!api.loggedIn) return const LoginScreen();
              if (api.store == null) return const StorePickerScreen();
              return Shell(key: ValueKey('${api.store!.id}-${lang.code}'));
            },
          ),
        ),
      );
}
