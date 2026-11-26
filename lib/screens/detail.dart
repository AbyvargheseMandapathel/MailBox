import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../store.dart';
import 'compose.dart';
import 'home.dart';

class DetailScreen extends StatefulWidget {
  final Mail mail;
  const DetailScreen({super.key, required this.mail});
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Mail mail = widget.mail;

  @override
  void initState() {
    super.initState();
    context.read<MailStore>().open(widget.mail).then((m) {
      if (mounted) setState(() => mail = m);
    });
  }

  void _reply(Mail m, {bool forward = false}) {
    final s = context.read<MailStore>();
    final acc = s.account(m.accountId) ?? s.accounts.first;
    final subj = m.subject;
    final quoted = '\n\nOn ${DateFormat.yMMMd().add_jm().format(m.date)}, ${m.sender} wrote:\n'
        '${m.text.split('\n').map((l) => '> $l').join('\n')}';
    final d = forward
        ? Draft(account: acc, subject: 'Fwd: $subj', body: quoted)
        : Draft(
            account: acc,
            to: [m.box == Box.sent ? (m.to.firstOrNull ?? '') : m.fromEmail],
            subject: RegExp(r'^re:', caseSensitive: false).hasMatch(subj) ? subj : 'Re: $subj',
            body: quoted,
            inReplyTo: m.messageId,
          );
    Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(draft: d)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MailStore>();
    final thread = s.thread(mail);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
              tooltip: 'Archive',
              icon: const Icon(Icons.archive_outlined),
              onPressed: () {
                s.mutate(mail, (m) => m.archived = true);
                Navigator.pop(context);
              }),
          IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                s.mutate(mail, (m) => m.trashed = true);
                Navigator.pop(context);
              }),
          IconButton(
              tooltip: 'Mark unread',
              icon: const Icon(Icons.mark_email_unread_outlined),
              onPressed: () {
                s.mutate(mail, (m) => m.read = false);
                Navigator.pop(context);
              }),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Row(children: [
          Expanded(child: Text(mail.subject, style: Theme.of(context).textTheme.headlineSmall)),
          IconButton(
            icon: Icon(mail.starred ? Icons.star : Icons.star_border, color: mail.starred ? Colors.amber : null),
            onPressed: () => s.mutate(mail, (m) => m.starred = !m.starred),
          ),
        ]),
        const SizedBox(height: 8),
        for (final m in thread.isEmpty ? [mail] : thread)
          _MessageCard(mail: m, initiallyOpen: m.uid == mail.uid || thread.length <= 1),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
                icon: const Icon(Icons.reply), label: const Text('Reply'), onPressed: () => _reply(mail)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
                icon: const Icon(Icons.forward), label: const Text('Forward'), onPressed: () => _reply(mail, forward: true)),
          ),
        ]),
      ]),
    );
  }
}

class _MessageCard extends StatefulWidget {
  final Mail mail;
  final bool initiallyOpen;
  const _MessageCard({required this.mail, required this.initiallyOpen});
  @override
  State<_MessageCard> createState() => _MessageCardState();
}

class _MessageCardState extends State<_MessageCard> {
  late bool open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final m = widget.mail;
    final acc = context.read<MailStore>().account(m.accountId);
    return Card(
      elevation: 0,
      color: const Color(0xFF0F0F0F),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFF2A2A2A))),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          onTap: () => setState(() => open = !open),
          leading: CircleAvatar(
              backgroundColor: avatarColor(m.sender),
              child: Text(m.sender.isEmpty ? '?' : m.sender[0].toUpperCase(), style: const TextStyle(color: Colors.white))),
          title: Text(m.sender, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(open ? 'to ${m.to.join(", ")}${acc != null ? "  •  ${acc.label}" : ""}' : m.snippet,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54)),
          trailing: Text(shortDate(m.date), style: const TextStyle(fontSize: 12, color: Colors.white54)),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: m.html != null && m.html!.trim().isNotEmpty
                ? HtmlWidget(m.html!, textStyle: const TextStyle(color: Colors.white70))
                : SelectableText(m.text, style: const TextStyle(height: 1.5, color: Colors.white70)),
          ),
      ]),
    );
  }
}
