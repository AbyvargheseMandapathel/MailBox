import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../store.dart';

class ComposeScreen extends StatefulWidget {
  final Draft draft;
  const ComposeScreen({super.key, required this.draft});
  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  late Account account = widget.draft.account;
  late final to = TextEditingController(text: widget.draft.to.join(', '));
  late final subject = TextEditingController(text: widget.draft.subject);
  late final body = TextEditingController(text: widget.draft.body);
  bool sending = false;

  Future<void> _send() async {
    final recipients = to.text.split(RegExp(r'[,;\s]+')).where((e) => e.contains('@')).toList();
    final msg = ScaffoldMessenger.of(context);
    if (recipients.isEmpty) {
      msg.showSnackBar(const SnackBar(content: Text('Add a valid recipient')));
      return;
    }
    setState(() => sending = true);
    final nav = Navigator.of(context);
    try {
      await context.read<MailStore>().send(Draft(
          account: account,
          to: recipients,
          subject: subject.text,
          body: body.text,
          inReplyTo: widget.draft.inReplyTo));
      nav.pop();
      msg.showSnackBar(const SnackBar(content: Text('Message sent')));
    } catch (e) {
      setState(() => sending = false);
      msg.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = context.read<MailStore>().accounts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compose'),
        actions: [
          IconButton(
            icon: sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            onPressed: sending ? null : _send,
          ),
        ],
      ),
      body: Column(children: [
        ListTile(
          leading: const Text('From', style: TextStyle(color: Colors.white54)),
          title: DropdownButtonHideUnderline(
            child: DropdownButton<Account>(
              value: account,
              isExpanded: true,
              dropdownColor: const Color(0xFF1A1A1A),
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a,
                    child: Row(children: [
                      CircleAvatar(radius: 6, backgroundColor: Color(a.color)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${a.label} <${a.email}>', overflow: TextOverflow.ellipsis)),
                    ]),
                  )
              ],
              onChanged: (a) => setState(() => account = a!),
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: to,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(prefixText: 'To   ', border: InputBorder.none),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(controller: subject, decoration: const InputDecoration(hintText: 'Subject', border: InputBorder.none)),
        ),
        const Divider(height: 1),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: body,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(hintText: 'Compose email', border: InputBorder.none),
            ),
          ),
        ),
      ]),
    );
  }
}
