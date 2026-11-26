import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/imap_service.dart';
import '../services/resend_service.dart';
import '../store.dart';

const _palette = [0xFF8AB4F8, 0xFF81C995, 0xFFF28B82, 0xFFFDD663, 0xFFC58AF9, 0xFF78D9EC];

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MailStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      body: ListView(children: [
        for (final a in s.accounts)
          ListTile(
            leading: CircleAvatar(backgroundColor: Color(a.color), radius: 10),
            title: Text(a.label),
            subtitle: Text('${a.email}  •  ${a.type == AccountType.resend ? "Resend" : "IMAP"}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => showDialog(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text('Remove ${a.label}?'),
                  content: const Text('Cached mail for this account will be deleted from the device.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
                    TextButton(
                        onPressed: () {
                          s.removeAccount(a.id);
                          Navigator.pop(d);
                        },
                        child: const Text('Remove')),
                  ],
                ),
              ),
            ),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add Resend account'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AddScreen(AccountType.resend))),
        ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add external account (IMAP / SMTP)'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AddScreen(AccountType.imap))),
        ),
      ]),
    );
  }
}

class _AddScreen extends StatefulWidget {
  final AccountType type;
  const _AddScreen(this.type);
  @override
  State<_AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<_AddScreen> {
  final label = TextEditingController();
  final email = TextEditingController();
  final apiKey = TextEditingController();
  final imapHost = TextEditingController();
  final imapPort = TextEditingController(text: '993');
  final smtpHost = TextEditingController();
  final smtpPort = TextEditingController(text: '465');
  final user = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;
  String? err;

  Widget _f(String l, TextEditingController c, {bool obscure = false, TextInputType? kb}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: obscure,
          keyboardType: kb,
          autocorrect: false,
          decoration: InputDecoration(labelText: l, border: const OutlineInputBorder()),
        ),
      );

  Future<void> _save() async {
    final s = context.read<MailStore>();
    final nav = Navigator.of(context);
    final isResend = widget.type == AccountType.resend;
    final a = Account(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: widget.type,
      label: label.text.trim().isEmpty ? email.text.trim() : label.text.trim(),
      email: email.text.trim(),
      color: _palette[s.accounts.length % _palette.length],
      apiKey: apiKey.text.trim(),
      imapHost: imapHost.text.trim(),
      imapPort: int.tryParse(imapPort.text) ?? 993,
      smtpHost: smtpHost.text.trim(),
      smtpPort: int.tryParse(smtpPort.text) ?? 465,
      username: user.text.trim().isEmpty ? email.text.trim() : user.text.trim(),
      password: pass.text,
    );
    setState(() {
      busy = true;
      err = null;
    });
    try {
      if (isResend) {
        await ResendService(a).verify();
      } else {
        await ImapService(a).verify();
      }
      await s.addAccount(a);
      nav.pop();
    } catch (e) {
      setState(() {
        busy = false;
        err = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isResend = widget.type == AccountType.resend;
    return Scaffold(
      appBar: AppBar(title: Text(isResend ? 'Add Resend' : 'Add external account')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _f('Display name', label),
        _f(isResend ? 'From address (verified domain)' : 'Email address', email, kb: TextInputType.emailAddress),
        if (isResend) ...[
          _f('Resend API key (re_...)', apiKey, obscure: true),
          const Text(
            'Receiving needs inbound enabled on your Resend domain. The key must have full access to read received mail.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ] else ...[
          Row(children: [
            Expanded(flex: 3, child: _f('IMAP host', imapHost)),
            const SizedBox(width: 8),
            Expanded(child: _f('Port', imapPort, kb: TextInputType.number)),
          ]),
          Row(children: [
            Expanded(flex: 3, child: _f('SMTP host', smtpHost)),
            const SizedBox(width: 8),
            Expanded(child: _f('Port', smtpPort, kb: TextInputType.number)),
          ]),
          _f('Username (blank = email)', user),
          _f('Password / app password', pass, obscure: true),
        ],
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _save,
          child: busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Verify & add'),
        ),
      ]),
    );
  }
}
