import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'i18n.dart';
import 'join.dart';
import 'notifier.dart';
import 'screens/join.dart';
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
    // Invite links are handled once the saved login is known (a signed-in person can't join by link).
    api.restore().then((_) => join.load());
    api.addListener(_sync);
  }

  int? _watching;

  /// Start/stop new-order alerts whenever the login or selected store changes.
  void _sync() {
    final id = api.loggedIn ? api.store?.id : null;
    if (id == _watching) return;
    // Screens opened for the previous login or store would sit on top of the new one.
    if (_watching != null) navigatorKey.currentState?.popUntil((r) => r.isFirst);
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
            listenable: Listenable.merge([api, join]),
            builder: (_, _) {
              if (!api.ready || (!api.loggedIn && !join.ready)) return const Scaffold(body: Center(child: CircularProgressIndicator()));
              if (!api.loggedIn) return _signedOut();
              if (api.store == null) return StorePickerScreen(); // not const, see _signedOut
              return Shell(key: ValueKey('${api.store!.id}-${lang.code}'));
            },
          ),
        ),
      );

  /// Not signed in: a join request in progress (from an invite link) shows its step, otherwise the sign-in screen.
  /// The join screens read [join] while building, so they're made fresh (not const) on every change: a const
  /// widget would be skipped and keep showing old state (e.g. a spinner after the invite has loaded, or the
  /// old language).
  // ignore_for_file: prefer_const_constructors
  Widget _signedOut() {
    if (join.key != null) {
      return switch (join.status) {
        'pending' => JoinWaitingScreen(),
        'approved' => JoinRegisterScreen(),
        _ => JoinEndedScreen(),
      };
    }
    if (join.token != null) return JoinRequestScreen();
    return LoginScreen();
  }
}
