import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../api.dart';
import '../i18n.dart';
import '../contact.dart';
import '../models.dart';
import '../notifier.dart';
import '../pay_badge.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_templates.dart';
import 'order_tracking.dart';

/// Conversation with a customer about one order.
/// Chat: shown on the customer's order page (they can reply there, and photos work). SMS: texted by the server.
/// WhatsApp: opened on this phone and logged here. A reply that arrives by phone or WhatsApp can be logged by hand.
class ChatPanel extends StatefulWidget {
  final OrderDetail order;
  const ChatPanel({super.key, required this.order});
  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final text = TextEditingController();
  final scroll = ScrollController();
  List<ChatMessage>? messages;
  Object? error;
  Timer? timer;
  bool sending = false;
  String channel = 'chat';

  OrderDetail get o => widget.order;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 8), (_) => load(quiet: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> load({bool quiet = false}) async {
    try {
      final m = await api.chatMessages(o.id);
      if (!mounted) return;
      final grew = messages == null || m.length != messages!.length;
      setState(() => (messages = m, error = null));
      if (grew) {
        notifier.refreshUnread(); // opening a conversation reads it, so the badge drops
        WidgetsBinding.instance.addPostFrameCallback((_) => _toEnd());
      }
    } catch (e) {
      if (mounted && !quiet) setState(() => error = e);
    }
  }

  void _toEnd() {
    if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> send({List<int>? photo, String photoName = 'photo.jpg'}) async {
    final body = text.text.trim();
    if ((body.isEmpty && photo == null) || sending) return;
    setState(() => sending = true);
    try {
      if (channel == 'whatsapp') {
        final opened = await openWhatsApp(context, o.customerPhone, text: body);
        if (!opened) return;
      }
      await api.sendChat(o.id, body, channel: channel, photo: photo, photoName: photoName);
      if (!mounted) return;
      if (text.text.trim() == body) text.clear(); // keep what was typed while sending
      await load();
    } on ApiException catch (e) {
      if (mounted) toast(context, channel == 'sms' ? tr('SMS could not be sent. {error}', {'error': e.message}) : e.message);
      await load(quiet: true);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> attach() async {
    if (channel != 'chat') setState(() => channel = 'chat'); // photos only travel through the order chat
    final photo = await tryPick(context, () async {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
      return x == null ? null : (await x.readAsBytes(), x.name);
    });
    if (photo == null || !mounted) return;
    final (bytes, name) = photo;
    await send(photo: bytes, photoName: name.isEmpty ? 'photo.jpg' : name);
  }

  Future<void> quickReplies() async {
    final picked = await showModalBottomSheet<QuickReply>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .75),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 14, 20, 16), children: [
            Text(tr('Quick replies'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(tr('Tap one to put it in the message box, then edit or send.'), style: const TextStyle(fontSize: 12, color: C.sub)),
            const SizedBox(height: 12),
            for (final q in quickRepliesFor(o))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: C.card,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.line)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(ctx, q),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(q.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(q.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.sub, height: 1.3)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      text.text = picked.text;
      text.selection = TextSelection.collapsed(offset: picked.text.length);
    });
  }

  Future<void> logReply() async {
    final c = TextEditingController();
    final body = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr("Add the customer's reply"), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(tr('For replies that came by phone, SMS or WhatsApp. Type what they said so it is saved with this order.'), style: const TextStyle(fontSize: 12, color: C.sub)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: tr('e.g. Please deliver after 6 PM'),
              filled: true,
              fillColor: C.bg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(tr('Save reply'), onPressed: () => Navigator.pop(ctx, c.text.trim())),
        ]),
      ),
    );
    if (body == null || body.isEmpty) return;
    try {
      await api.sendChat(o.id, body, channel: 'note', incoming: true);
      await load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = messages;
    final items = o.items.map((l) => '${n(l.quantity)} × ${l.name}').join(', ');
    return Column(children: [
      // Pinned order summary, so you never have to leave the chat to check what the customer ordered.
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(tr('Order #{n}', {'n': o.shortNumber}), style: mono(12, null, FontWeight.w700)),
            const Spacer(),
            Pill(o.woo.label, o.woo.color, icon: o.woo.icon),
          ]),
          const SizedBox(height: 4),
          Text(items, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          Row(children: [
            Text(money(o.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(width: 10),
            PayLogo(payOf(o.paymentMethod), height: 18),
            if (o.paymentStatus == 'paid') const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.check_circle, size: 14, color: C.green)),
          ]),
        ]),
      ),
      Expanded(
        child: list == null
            ? Center(child: error == null ? const CircularProgressIndicator() : Text('$error', style: const TextStyle(color: C.sub)))
            : list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.chat_bubble_outline, size: 40, color: C.neutral),
                        const SizedBox(height: 10),
                        Text(tr('Start a chat with {name}', {'name': o.customerName}), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(tr('Tap the lightning icon for ready-made replies.'), textAlign: TextAlign.center, style: const TextStyle(color: C.sub, fontSize: 13)),
                      ]),
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    itemBuilder: (_, i) => _Bubble(list[i], showDay: i == 0 || _day(list[i - 1].at) != _day(list[i].at)),
                  ),
      ),
      Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.line))),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Text(tr('Send via'), style: const TextStyle(fontSize: 11, color: C.sub)),
              const SizedBox(width: 8),
              _chip(tr('Chat'), Icons.forum_outlined, 'chat'),
              const SizedBox(width: 6),
              _chip('SMS', Icons.sms_outlined, 'sms'),
              const SizedBox(width: 6),
              _chip('WhatsApp', Icons.chat, 'whatsapp'),
              const Spacer(),
              IconButton(
                tooltip: tr("Add the customer's reply"),
                onPressed: logReply,
                icon: const Icon(Icons.reply, size: 19, color: C.sub),
                visualDensity: VisualDensity.compact,
              ),
            ]),
            if (channel == 'chat')
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(tr("Shows on the customer's order page. They get one SMS with the link, then can reply there."), style: const TextStyle(fontSize: 10, color: C.neutral)),
                ),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(tooltip: tr('Quick replies'), onPressed: quickReplies, icon: const Icon(Icons.bolt, color: C.orange), visualDensity: VisualDensity.compact),
              IconButton(tooltip: tr('Send a photo'), onPressed: sending ? null : attach, icon: const Icon(Icons.photo_outlined, color: C.sub), visualDensity: VisualDensity.compact),
              Expanded(
                child: TextField(
                  controller: text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: switch (channel) { 'sms' => tr('Type an SMS...'), 'whatsapp' => tr('Type a WhatsApp message...'), _ => tr('Type a message...') },
                    filled: true,
                    fillColor: C.chip,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: sending ? null : () => send(),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(color: C.primary, shape: BoxShape.circle),
                  child: sending
                      ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send, color: Colors.white, size: 19),
                ),
              ),
            ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _chip(String label, IconData icon, String value) {
    final on = channel == value;
    return GestureDetector(
      onTap: () => setState(() => channel = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: on ? C.primary : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? C.primary : C.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: on ? Colors.white : C.sub),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : C.text)),
        ]),
      ),
    );
  }

  String _day(String iso) => (DateTime.tryParse(iso)?.toLocal().toString() ?? '').split(' ').first;
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  final bool showDay;
  const _Bubble(this.m, {required this.showDay});

  static bool _isToday(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal(), now = DateTime.now();
    return t != null && t.year == now.year && t.month == now.month && t.day == now.day;
  }

  void _view(BuildContext context) => showDialog(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: InteractiveViewer(child: Image.network(api.photoUrl(m.photo!), headers: api.authHeaders, fit: BoxFit.contain)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final mine = m.mine;
    final failed = m.status == 'failed';
    final via = switch (m.channel) { 'whatsapp' => 'WhatsApp', 'sms' => 'SMS', 'chat' => tr('Chat'), 'call' => tr('Call'), _ => tr('Logged') };
    final fg = failed ? C.red : (mine ? Colors.white : C.text);
    return Column(children: [
      if (showDay)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Tag(_isToday(m.at) ? tr('TODAY') : (timeAgo(m.at).split(',').first).toUpperCase()),
        ),
      Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
          decoration: BoxDecoration(
            color: failed ? const Color(0xFFFDECEC) : (mine ? C.primary : C.chip),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.photo != null)
              GestureDetector(
                onTap: () => _view(context),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(api.photoUrl(m.photo!), headers: api.authHeaders, height: 180, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(height: 60, child: Center(child: Icon(Icons.broken_image_outlined)))),
                ),
              ),
            if (!m.isPhotoOnly) ...[
              if (m.photo != null) const SizedBox(height: 6),
              Text(m.body, style: TextStyle(color: fg, height: 1.3)),
            ],
            const SizedBox(height: 4),
            Text(
              '${timeAgo(m.at)} · ${mine ? via : tr('Customer ({via})', {'via': via})}${failed ? ' · ${tr('not sent')}' : ''}',
              style: TextStyle(fontSize: 10, color: failed ? C.red : (mine ? Colors.white60 : C.sub)),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Messages tab: every conversation, newest first, plus recent orders to start a new one.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  Future<(List<ChatThread>, List<OrderSummary>)> _load() async {
    final r = await Future.wait([api.chatThreads(), api.orders(perPage: 8)]);
    return (r[0] as List<ChatThread>, (r[1] as Paged<OrderSummary>).items);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Messages'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        body: Loader<(List<ChatThread>, List<OrderSummary>)>(
          load: _load,
          poll: const Duration(seconds: 30),
          builder: (context, d, reload) {
            final (threads, recent) = d;
            final talking = threads.map((t) => t.orderId).toSet();
            final starters = recent.where((o) => !talking.contains(o.id)).toList();
            Future<void> open(int id) async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: id, openChat: true)));
              notifier.refreshUnread();
              reload(silent: true);
            }

            return ListView(padding: const EdgeInsets.all(16), physics: const AlwaysScrollableScrollPhysics(), children: [
              SectionLabel(tr('Conversations')),
              if (threads.isEmpty)
                AppCard(
                  child: Row(children: [
                    const Icon(Icons.chat_bubble_outline, color: C.neutral),
                    const SizedBox(width: 12),
                    Expanded(child: Text(tr('No conversations yet. Pick an order below to message its customer.'), style: const TextStyle(color: C.sub, fontSize: 13))),
                  ]),
                ),
              for (final t in threads)
                AppCard(
                  onTap: () => open(t.orderId),
                  child: Row(children: [
                    Avatar(initialsOf(t.customerName), size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(t.customerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                          Text(timeAgo(t.last.at), style: TextStyle(fontSize: 11, color: t.unread > 0 ? C.secondary : C.sub, fontWeight: t.unread > 0 ? FontWeight.w700 : FontWeight.w400)),
                        ]),
                        Text(tr('Order #{n}', {'n': t.shortNumber}), style: mono(11, C.sub)),
                        const SizedBox(height: 2),
                        Row(children: [
                          Expanded(
                            child: Text(
                              '${t.last.mine ? tr('You: ') : ''}${t.last.isPhotoOnly ? '📷 ${tr('Photo')}' : t.last.body}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, fontWeight: t.unread > 0 ? FontWeight.w800 : FontWeight.w400),
                            ),
                          ),
                          if (t.unread > 0)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(10)),
                              child: Text(n(t.unread), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                            ),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              if (starters.isNotEmpty) ...[
                SectionLabel(tr('Start a conversation')),
                for (final o in starters)
                  AppCard(
                    onTap: () => open(o.id),
                    child: Row(children: [
                      Avatar(initialsOf(o.customerName), size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(o.customerName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${tr('Order #{n}', {'n': o.shortNumber})} · ${o.label}', style: const TextStyle(fontSize: 12, color: C.sub)),
                        ]),
                      ),
                      const Icon(Icons.chat_outlined, size: 18, color: C.sub),
                    ]),
                  ),
              ],
            ]);
          },
        ),
      );
}
