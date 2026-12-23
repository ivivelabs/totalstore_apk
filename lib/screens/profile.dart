import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../api.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets.dart';

/// The signed-in person's profile: photo, name, and the account details the dashboard knows.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final name = TextEditingController(text: api.user?.name ?? '');
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => busy = true);
    try {
      await job();
      if (mounted) toast(context, done);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pick(ImageSource source) async {
    final photo = await tryPick(context, () async {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 800, maxHeight: 800, imageQuality: 85);
      return f == null ? null : (await f.readAsBytes(), f.name);
    });
    if (photo == null || !mounted) return;
    final (bytes, name) = photo;
    await _run(() => api.uploadAvatar(bytes, name.isEmpty ? 'photo.jpg' : name), tr('Photo updated'));
  }

  void _photoOptions() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Take a photo')),
              onTap: () {
                Navigator.pop(sheet);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Choose from gallery')),
              onTap: () {
                Navigator.pop(sheet);
                _pick(ImageSource.gallery);
              },
            ),
            if (api.user?.avatarUrl != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: C.red),
                title: Text(tr('Remove photo'), style: const TextStyle(color: C.red)),
                onTap: () {
                  Navigator.pop(sheet);
                  _run(api.removeAvatar, tr('Photo removed'));
                },
              ),
          ]),
        ),
      );

  void _saveName() {
    final v = name.text.trim();
    if (v.isEmpty || v == api.user?.name) return;
    FocusScope.of(context).unfocus();
    _run(() => api.updateName(v), tr('Name saved'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('My profile'))),
      body: ListenableBuilder(
        listenable: api,
        builder: (context, _) {
          final u = api.user, s = api.store;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Center(
              child: GestureDetector(
                onTap: busy ? null : _photoOptions,
                child: Stack(children: [
                  const MeAvatar(size: 104),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: C.brand, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.primary))
                          : const Icon(Icons.photo_camera, size: 18, color: C.primary),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: busy ? null : _photoOptions,
                child: Text(u?.avatarUrl == null ? tr('Add a photo') : tr('Change photo')),
              ),
            ),
            const SizedBox(height: 8),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: name,
                  enabled: !busy,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveName(),
                  decoration: InputDecoration(labelText: tr('Your name')),
                ),
                const SizedBox(height: 12),
                PrimaryButton(tr('Save name'), onPressed: busy ? null : _saveName),
              ]),
            ),
            SectionLabel(tr('Account')),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                ListTile(leading: const Icon(Icons.mail_outline), title: Text(tr('Email')), subtitle: Text(u?.email ?? '')),
                if (u?.phone != null) ...[
                  const Divider(height: 1, color: C.line),
                  ListTile(leading: const Icon(Icons.phone_outlined), title: Text(tr('Phone')), subtitle: Text(u!.phone!)),
                ],
                const Divider(height: 1, color: C.line),
                ListTile(
                  leading: StoreMark(url: s?.logoUrl, size: 28),
                  title: Text(s?.name ?? ''),
                  subtitle: Text(s?.isOwner == true ? tr('Owner') : tr('Team member')),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: busy ? null : () => showDialog(context: context, builder: (_) => const _DeleteAccountDialog()),
              style: TextButton.styleFrom(foregroundColor: C.red),
              child: Text(tr('Delete account')),
            ),
          ]);
        },
      ),
    );
  }
}

/// Says what is erased and asks for the password. Google Play and Apple require deleting an account in the app.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final password = TextEditingController();
  final owned = [for (final s in api.stores) if (s.isOwner) s.name];
  bool busy = false;
  String? error;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (busy) return;
    if (password.text.isEmpty) return setState(() => error = tr('Enter your password'));
    final messenger = ScaffoldMessenger.of(context); // this dialog closes once the account is signed out
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final date = await api.deleteAccount(password.text);
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 12),
        content: Text(tr('Your account is closed. Everything is erased on {date}. To undo it, write to info@kenabecha.store.', {'date': date})),
      ));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !busy,
        child: AlertDialog(
          scrollable: true,
          title: Text(tr('Delete your account?')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (owned.isNotEmpty) ...[
              Text(tr('These stores close now, for your team too: {stores}', {'stores': owned.join(', ')}), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(tr('After 30 days your account and all their products, orders, customers and photos are erased for good.')),
            ] else
              Text(tr('You lose access now. After 30 days your account is erased for good. The stores you work in stay open.')),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              enabled: !busy,
              obscureText: true,
              onSubmitted: (_) => _delete(),
              decoration: InputDecoration(labelText: tr('Password'), errorText: error, errorMaxLines: 3),
            ),
          ]),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: busy ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: C.red),
              child: Text(busy ? tr('Deleting...') : tr('Delete account')),
            ),
          ],
        ),
      );
}
