import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
import '../i18n.dart';
import '../join.dart';
import '../theme.dart';
import '../widgets.dart';

/// The page frame shared by the join screens: centred, like the sign-in screen, with the store's logo on top.
class _JoinPage extends StatelessWidget {
  const _JoinPage({required this.children, this.icon});

  final List<Widget> children;

  /// Shown instead of the store logo (e.g. a clock while waiting).
  final Widget? icon;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Row(children: [icon ?? StoreMark(url: join.storeLogo, size: 56)]),
                  ),
                  ...children,
                ]),
              ),
            ),
          ),
        ),
      );
}

InputDecoration _dec(String l, {String? hint}) => InputDecoration(
      labelText: l,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
    );

Widget _error(String? e) => e == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 12), child: Text(e, style: const TextStyle(color: C.red)));

String get _store => join.storeName ?? tr('the store');

/// Opened from an invite link: the person gives their name and mobile number and asks to join.
class JoinRequestScreen extends StatefulWidget {
  const JoinRequestScreen({super.key});
  @override
  State<JoinRequestScreen> createState() => _JoinRequestScreenState();
}

class _JoinRequestScreenState extends State<JoinRequestScreen> {
  final name = TextEditingController();
  final phone = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (name.text.trim().isEmpty || phone.text.trim().isEmpty) {
      setState(() => error = tr('Enter your name and mobile number.'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await join.sendRequest(name.text.trim(), phone.text.trim());
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (join.loadingInvite) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (join.inviteError != null) {
      return _JoinPage(
        icon: const Icon(Icons.link_off, size: 56, color: C.sub),
        children: [
          Text(tr('Invite link'), style: Txt.title()),
          const SizedBox(height: 8),
          Text(join.inviteError!, style: const TextStyle(color: C.sub, fontSize: 15)),
          const SizedBox(height: 24),
          GhostButton(tr('Retry'), icon: Icons.refresh, onPressed: join.openInvite),
          const SizedBox(height: 10),
          PrimaryButton(tr('OK'), onPressed: join.reset),
        ],
      );
    }
    return _JoinPage(children: [
      Text(tr('Join {store}', {'store': _store}), style: Txt.title()),
      const SizedBox(height: 6),
      Text(tr("Send a request to join. The store's owner will approve you, then you can create your account."), style: const TextStyle(color: C.sub)),
      const SizedBox(height: 24),
      TextField(
        controller: name,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
        textInputAction: TextInputAction.next,
        decoration: _dec(tr('Your name')),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: phone,
        keyboardType: TextInputType.phone,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+]'))],
        autofillHints: const [AutofillHints.telephoneNumber],
        onSubmitted: (_) => submit(),
        decoration: _dec(tr('Mobile number'), hint: '01XXXXXXXXX'),
      ),
      _error(error),
      const SizedBox(height: 20),
      PrimaryButton(busy ? tr('Sending...') : tr('Send request'), onPressed: busy ? null : submit),
      const SizedBox(height: 8),
      TextButton(onPressed: busy ? null : join.reset, child: Text(tr('I already have an account. Sign in'))),
    ]);
  }
}

/// Request sent: waits for the owner. Checks every 15 seconds while shown and whenever the app comes back.
class JoinWaitingScreen extends StatefulWidget {
  const JoinWaitingScreen({super.key});
  @override
  State<JoinWaitingScreen> createState() => _JoinWaitingScreenState();
}

class _JoinWaitingScreenState extends State<JoinWaitingScreen> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => join.checkStatus());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) join.checkStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkNow() async {
    final err = await join.checkStatus();
    if (!mounted) return;
    if (err != null) {
      toast(context, err);
    } else if (join.status == 'pending') {
      toast(context, tr('Not approved yet'));
    }
  }

  Future<void> _cancel() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Cancel request?')),
        content: Text(tr('You will need the invite link again to join {store}.', {'store': _store})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Keep waiting'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Cancel request'))),
        ],
      ),
    );
    if (yes == true) join.reset();
  }

  @override
  Widget build(BuildContext context) => _JoinPage(
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: C.tint, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.schedule, size: 30, color: C.secondary),
        ),
        children: [
          Text(tr('Request sent'), style: Txt.title()),
          const SizedBox(height: 8),
          Text(tr("Waiting for {store}'s owner to approve you.", {'store': _store}), style: const TextStyle(color: C.sub, fontSize: 15)),
          const SizedBox(height: 20),
          AppCard(
            child: Row(children: [
              StoreMark(url: join.storeLogo, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(join.name ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  if (join.phone != null) Text(join.phone!, style: const TextStyle(color: C.sub)),
                ]),
              ),
              Pill(tr('Waiting'), C.tertiary),
            ]),
          ),
          const SizedBox(height: 4),
          Text(tr('This page updates by itself once you are approved.'), style: const TextStyle(color: C.sub, fontSize: 13)),
          const SizedBox(height: 20),
          PrimaryButton(join.checking ? tr('Checking...') : tr('Check now'), icon: Icons.refresh, onPressed: join.checking ? null : _checkNow),
          const SizedBox(height: 8),
          TextButton(onPressed: _cancel, child: Text(tr('Cancel request'))),
        ],
      );
}

/// Approved: the person creates their account and is signed in to the store.
class JoinRegisterScreen extends StatefulWidget {
  const JoinRegisterScreen({super.key});
  @override
  State<JoinRegisterScreen> createState() => _JoinRegisterScreenState();
}

class _JoinRegisterScreenState extends State<JoinRegisterScreen> {
  late final name = TextEditingController(text: join.name ?? '');
  final email = TextEditingController();
  final pass = TextEditingController();
  bool busy = false, hide = true;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (name.text.trim().isEmpty || email.text.trim().isEmpty || pass.text.isEmpty) {
      setState(() => error = tr('Fill in your name, email and password.'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await join.register(personName: name.text.trim(), email: email.text.trim(), password: pass.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _JoinPage(children: [
        Row(children: [
          const Icon(Icons.check_circle, color: C.green, size: 20),
          const SizedBox(width: 6),
          Flexible(child: Text(tr('Approved by {store}', {'store': _store}), style: const TextStyle(color: C.green, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 8),
        Text(tr('Create your account'), style: Txt.title()),
        const SizedBox(height: 6),
        Text(tr('You will sign in with this email and password. If the email already has a KenaBecha account, enter its password.'),
            style: const TextStyle(color: C.sub)),
        const SizedBox(height: 24),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          decoration: _dec(tr('Your name')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: _dec(tr('Email')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: pass,
          obscureText: hide,
          autofillHints: const [AutofillHints.newPassword],
          onSubmitted: (_) => submit(),
          decoration: _dec(tr('Password')).copyWith(
            suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility, size: 20), onPressed: () => setState(() => hide = !hide)),
          ),
        ),
        _error(error),
        const SizedBox(height: 20),
        PrimaryButton(busy ? tr('Creating account...') : tr('Create account'), onPressed: busy ? null : submit),
      ]);
}

/// The request ended without an account to sign in to here: rejected, already registered, or no longer known.
class JoinEndedScreen extends StatelessWidget {
  const JoinEndedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String title, String body) = switch (join.status) {
      'registered' => (
          Icons.check_circle_outline,
          C.green,
          tr('Your account is ready'),
          tr('Your account for {store} has already been created. Sign in with your email and password.', {'store': _store}),
        ),
      'rejected' => (
          Icons.block,
          C.red,
          tr('Request not approved'),
          tr("{store}'s owner did not approve your request. Ask them for a new invite link if this is a mistake.", {'store': _store}),
        ),
      _ => (
          Icons.link_off,
          C.sub,
          tr('Request not found'),
          tr('This join request no longer exists. Ask the store owner for a new invite link.'),
        ),
    };
    return _JoinPage(
      icon: Icon(icon, size: 56, color: color),
      children: [
        Text(title, style: Txt.title()),
        const SizedBox(height: 8),
        Text(body, style: const TextStyle(color: C.sub, fontSize: 15)),
        const SizedBox(height: 24),
        PrimaryButton(tr('OK'), onPressed: join.reset),
      ],
    );
  }
}
