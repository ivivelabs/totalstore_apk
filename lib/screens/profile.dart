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
    final f = await ImagePicker().pickImage(source: source, maxWidth: 800, maxHeight: 800, imageQuality: 85);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    await _run(() => api.uploadAvatar(bytes, f.name.isEmpty ? 'photo.jpg' : f.name), tr('Photo updated'));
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
          ]);
        },
      ),
    );
  }
}
