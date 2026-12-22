import 'dart:async';
import 'dart:convert';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'i18n.dart';
import 'notifier.dart';

/// Joining a store by invite link (`https://app.kenabecha.store/join/<token>`).
///
/// The web page opens the app with `kenabecha://join/<token>`, or sends the person to Google Play with the
/// install referrer `invite=<token>`, read on the first launch. The person sends a join request and gets a
/// secret [key], kept on the phone so the "waiting for approval" screen survives restarts. Once the owner
/// approves, they create an account and are signed in to that store.
class JoinFlow extends ChangeNotifier {
  static const _kKey = 'join_key', _kInfo = 'join_info', _kReferrerRead = 'join_referrer_read';

  bool ready = false;

  /// The invite token from a link, before a request is sent (not saved).
  String? token;

  /// The invite is being looked up, or [inviteError] says why it can't be used.
  bool loadingInvite = false;
  String? inviteError;

  /// The sent request's secret, saved on the phone.
  String? key;

  /// pending, approved, rejected, registered, or gone (the server no longer knows the request).
  String status = 'pending';

  String? storeName, storeLogo, name, phone;

  StreamSubscription<Uri>? _links;

  /// Reads a saved request, then starts listening for invite links (and the Play install referrer once).
  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      key = p.getString(_kKey);
      final info = p.getString(_kInfo);
      if (key != null && info != null) _apply(jsonDecode(info));
    } catch (_) {}
    ready = true;
    notifyListeners();
    if (key != null) checkStatus();
    _listen();
    _readReferrer();
  }

  void _listen() {
    if (kIsWeb) return;
    try {
      final links = AppLinks();
      // The stream also delivers the link the app was opened with (cold start).
      _links = links.uriLinkStream.listen(_onLink, onError: (_) {});
    } catch (_) {}
  }

  void _onLink(Uri uri) {
    final t = tokenFrom(uri);
    if (t != null) receivedToken(t);
  }

  /// The token in `kenabecha://join/<token>` (or `https://…/join/<token>`), else null.
  static String? tokenFrom(Uri uri) {
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.scheme == 'kenabecha' && uri.host == 'join') return segs.isEmpty ? null : segs.first;
    if ((uri.scheme == 'https' || uri.scheme == 'http') && segs.length >= 2 && segs[0] == 'join') return segs[1];
    return null;
  }

  /// First launch after installing from Google Play: the referrer may carry `invite=<token>`.
  Future<void> _readReferrer() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_kReferrerRead) == true) return;
      await p.setBool(_kReferrerRead, true);
      final ref = (await PlayInstallReferrer.installReferrer).installReferrer;
      if (ref == null || ref.isEmpty) return;
      var q = ref;
      // Play may hand the referrer back still URL-encoded ("invite%3D…").
      if (!q.contains('=') && q.contains('%')) q = Uri.decodeComponent(q);
      final t = Uri.splitQueryString(q)['invite']?.trim();
      if (t != null && t.isNotEmpty && !api.loggedIn) receivedToken(t);
    } catch (_) {
      // Sideloaded APKs and phones without Google Play have no referrer.
    }
  }

  /// A link was opened. Ignored while signed in (the person would need to log out and make a new account),
  /// or while a request of theirs is still waiting or approved.
  void receivedToken(String t) {
    if (api.loggedIn) {
      final who = api.user?.name ?? '';
      messengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(tr("You're signed in as {name}. Log out first to join another store with a new account.", {'name': who})),
        duration: const Duration(seconds: 5),
      ));
      return;
    }
    if (key != null && (status == 'pending' || status == 'approved')) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(tr('You already have a request waiting for {store}.', {'store': storeName ?? ''}))));
      return;
    }
    if (key != null) {
      _forget();
      _persist();
    }
    if (t == token && inviteError == null) return;
    token = t;
    openInvite();
  }

  /// Looks up the store the invite is for.
  Future<void> openInvite() async {
    final t = token;
    if (t == null) return;
    loadingInvite = true;
    inviteError = null;
    storeName = storeLogo = null;
    notifyListeners();
    try {
      final r = await api.joinInvite(t);
      if (t != token) return;
      _store(r['store']);
    } on ApiException catch (e) {
      if (t != token) return;
      inviteError = e.status == 404 ? tr('This invite link no longer works.') : e.message;
    }
    loadingInvite = false;
    notifyListeners();
  }

  void _store(dynamic s) {
    if (s is! Map) return;
    storeName = s['name'] == null ? storeName : '${s['name']}';
    final logo = s['logo_url'];
    storeLogo = logo is String && logo.isNotEmpty ? logo : null;
  }

  void _apply(Map j) {
    status = '${j['status'] ?? status}';
    _store(j['store']);
    if (j['name'] != null) name = '${j['name']}';
    if (j['phone'] != null) phone = '${j['phone']}';
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (key == null) {
        await p.remove(_kKey);
        await p.remove(_kInfo);
        return;
      }
      await p.setString(_kKey, key!);
      await p.setString(_kInfo, jsonEncode({
        'status': status,
        'store': {'name': storeName, 'logo_url': storeLogo},
        'name': name,
        'phone': phone,
      }));
    } catch (_) {}
  }

  /// Sends the join request; throws [ApiException] with the server's message (e.g. a wrong phone number).
  Future<void> sendRequest(String personName, String personPhone) async {
    final t = token;
    if (t == null) return;
    final r = await api.sendJoinRequest(t, personName, personPhone);
    key = '${r['key']}';
    name = personName;
    phone = personPhone;
    status = '${r['status'] ?? 'pending'}';
    _store(r['store']);
    token = null;
    await _persist();
    notifyListeners();
  }

  bool checking = false;

  /// Asks the server how the request stands. Returns an error message when it couldn't tell.
  Future<String?> checkStatus() async {
    final k = key;
    if (k == null || checking) return null;
    checking = true;
    notifyListeners();
    String? error;
    try {
      final r = await api.joinStatus(k);
      if (k == key) _apply(r);
    } on ApiException catch (e) {
      if (e.status == 404) {
        status = 'gone';
      } else {
        error = e.message;
      }
    }
    checking = false;
    if (k == key) await _persist();
    notifyListeners();
    return error;
  }

  /// Creates the account for the approved request; on success the person is signed in and the request forgotten.
  Future<void> register({required String personName, required String email, required String password}) async {
    final k = key;
    if (k == null) return;
    try {
      await api.registerJoined(k, name: personName, email: email, password: password, storeName: storeName);
    } on ApiException catch (e) {
      // 409: not approved (any more) or already registered; show where the request stands.
      if (e.status == 409) checkStatus();
      rethrow;
    }
    _forget();
    await _persist();
    notifyListeners();
  }

  void _forget() {
    key = null;
    status = 'pending';
    name = phone = storeName = storeLogo = null;
  }

  /// Forgets the request (and any opened link) and goes back to the sign-in screen.
  Future<void> reset() async {
    _forget();
    token = null;
    inviteError = null;
    loadingInvite = false;
    await _persist();
    notifyListeners();
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }
}

final join = JoinFlow();
