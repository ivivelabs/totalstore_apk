import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool busy = false, hide = true;
  String? error;

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return; // the keyboard's Done key works while the button is off
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.login(email.text.trim(), pass.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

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
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const BrandMark(size: 56),
                      const Spacer(),
                      // Switch to the other language; shows that language's own name.
                      OutlinedButton.icon(
                        onPressed: () => lang.set(lang.isBangla ? 'en' : 'bn'),
                        icon: const Icon(Icons.translate, size: 16),
                        label: Text(lang.isBangla ? 'English' : 'বাংলা', style: const TextStyle(fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: C.text,
                          side: const BorderSide(color: C.line),
                          backgroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ]),
                  ),
                  Text(tr('KenaBecha Seller'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(tr('Sign in with your KenaBecha account'), style: const TextStyle(color: C.sub)),
                  const SizedBox(height: 24),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: _dec(tr('Email')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pass,
                    obscureText: hide,
                    onSubmitted: (_) => submit(),
                    decoration: _dec(tr('Password')).copyWith(
                      suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility, size: 20), onPressed: () => setState(() => hide = !hide)),
                    ),
                  ),
                  if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: C.red))),
                  const SizedBox(height: 20),
                  PrimaryButton(busy ? tr('Signing in...') : tr('Sign in'), onPressed: busy ? null : submit),
                ]),
              ),
            ),
          ),
        ),
      );

  InputDecoration _dec(String l) => InputDecoration(
        labelText: l,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      );
}

class StorePickerScreen extends StatelessWidget {
  const StorePickerScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(tr('Choose a store')),
          actions: [TextButton(onPressed: api.logout, child: Text(tr('Log out')))],
        ),
        body: api.stores.isEmpty
            ? Center(child: Text(tr('No stores are linked to this account.'), style: const TextStyle(color: C.sub)))
            : ListView(padding: const EdgeInsets.all(16), children: [
                for (final s in api.stores)
                  AppCard(
                    onTap: () => api.selectStore(s),
                    child: Row(children: [
                      Avatar(initialsOf(s.name), size: 40),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                      if (s.isOwner) Tag(tr('Owner')),
                      const Icon(Icons.chevron_right, color: C.sub),
                    ]),
                  ),
              ]),
      );
}
