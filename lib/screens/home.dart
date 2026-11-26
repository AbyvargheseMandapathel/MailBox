import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../store.dart';
import 'accounts.dart';
import 'compose.dart';
import 'detail.dart';

String shortDate(DateTime d) {
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return DateFormat.jm().format(d);
  if (d.year == now.year) return DateFormat.MMMd().format(d);
  return DateFormat.yMd().format(d);
}

Color avatarColor(String s) {
  final h = s.codeUnits.fold<int>(0, (a, b) => a * 31 + b) % 360;
  return HSLColor.fromAHSL(1, h.toDouble(), 0.45, 0.38).toColor();
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MailStore>();
    final mails = s.visible;

    return Scaffold(
      key: _scaffold,
      drawer: Drawer(child: _Sidebar(onPick: () => Navigator.pop(context))),
      appBar: AppBar(
        scrolledUnderElevation: 0,
        titleSpacing: 8,
        automaticallyImplyLeading: false,
        title: _searchBar(context, s),
      ),
      body: Column(children: [
        if (s.accounts.length > 1) _accountChips(s),
        if (s.domains.length > 1) _domainChips(s),
        if (s.error != null)
          MaterialBanner(
            backgroundColor: const Color(0xFF2B1A1A),
            content: Text(s.error!, maxLines: 2, overflow: TextOverflow.ellipsis),
            actions: [TextButton(onPressed: s.sync, child: const Text('RETRY'))],
          ),
        if (s.syncing) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: s.accounts.isEmpty
              ? _emptyAccounts(context)
              : RefreshIndicator(
                  onRefresh: s.sync,
                  child: mails.isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 160),
                          Icon(Icons.inbox_outlined, size: 64, color: Colors.white24),
                          SizedBox(height: 12),
                          Center(child: Text('Nothing here', style: TextStyle(color: Colors.white38))),
                        ])
                      : ListView.separated(
                          itemCount: mails.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                          itemBuilder: (_, i) => _MailTile(mail: mails[i]),
                        ),
                ),
        ),
      ]),
      floatingActionButton: s.accounts.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => ComposeScreen(draft: Draft(account: s.accounts.first)))),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Compose'),
            ),
    );
  }

  Widget _searchBar(BuildContext context, MailStore s) {
    return Material(
      color: const Color(0xFF1A1A1A),
      borderRadius: BorderRadius.circular(32),
      child: SizedBox(
        height: 48,
        child: Row(children: [
          IconButton(icon: const Icon(Icons.menu), onPressed: () => _scaffold.currentState?.openDrawer()),
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: s.setQuery,
              decoration: const InputDecoration(hintText: 'Search in mail', border: InputBorder.none),
            ),
          ),
          if (_search.text.isNotEmpty)
            IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  _search.clear();
                  s.setQuery('');
                }),
          IconButton(tooltip: 'Mark all read', icon: const Icon(Icons.done_all), onPressed: s.markAllRead),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountsScreen())),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFF1E2A3D),
                child: Text('${s.accounts.length}',
                    style: const TextStyle(color: Color(0xFF8AB4F8), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _accountChips(MailStore s) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: const Text('All accounts'),
                selected: s.accountFilter == null,
                onSelected: (_) => s.setFolder(s.folder),
              ),
            ),
            for (final a in s.accounts)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: Color(a.color), radius: 6),
                  label: Text(a.label),
                  selected: s.accountFilter == a.id,
                  onSelected: (_) => s.setFolder(s.folder, acc: a.id),
                ),
              ),
          ],
        ),
      );

  Widget _domainChips(MailStore s) => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: const Text('All domains'),
                selected: s.domainFilter == null,
                onSelected: (_) => s.setDomain(null),
              ),
            ),
            for (final d in s.domains)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: const Icon(Icons.language, size: 16),
                  label: Text(s.unread(acc: s.accountFilter, domain: d) > 0
                      ? '$d  ${s.unread(acc: s.accountFilter, domain: d)}'
                      : d),
                  selected: s.domainFilter == d,
                  onSelected: (_) => s.setDomain(s.domainFilter == d ? null : d),
                ),
              ),
          ],
        ),
      );

  Widget _emptyAccounts(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.mark_email_unread_outlined, size: 72, color: Colors.white24),
          const SizedBox(height: 16),
          const Text('Add your first account', style: TextStyle(fontSize: 20)),
          const SizedBox(height: 8),
          const Text('Connect Resend or any IMAP mailbox', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add account'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountsScreen())),
          ),
        ]),
      );
}

class _MailTile extends StatelessWidget {
  final Mail mail;
  const _MailTile({required this.mail});

  @override
  Widget build(BuildContext context) {
    final s = context.read<MailStore>();
    final acc = s.account(mail.accountId);
    final unread = !mail.read;
    final bold = unread ? FontWeight.w700 : FontWeight.w400;
    final who = mail.box == Box.sent ? 'To: ${mail.to.join(", ")}' : mail.sender;
    final initial = (mail.box == Box.sent ? (mail.to.firstOrNull ?? '?') : mail.sender);

    return Dismissible(
      key: ValueKey(mail.uid),
      background: Container(
          color: const Color(0xFF1B5E20), alignment: Alignment.centerLeft, padding: const EdgeInsets.only(left: 24),
          child: const Icon(Icons.archive_outlined, color: Colors.white)),
      secondaryBackground: Container(
          color: const Color(0xFF8E1B1B), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 24),
          child: const Icon(Icons.delete_outline, color: Colors.white)),
      onDismissed: (dir) => s.mutate(mail, (m) {
        if (dir == DismissDirection.startToEnd) {
          m.archived = true;
        } else {
          m.trashed = true;
        }
      }),
      child: ListTile(
        tileColor: unread ? const Color(0xFF0E0E0E) : Colors.black,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(mail: mail))),
        leading: Stack(clipBehavior: Clip.none, children: [
          CircleAvatar(
            backgroundColor: avatarColor(who),
            child: Text(initial.isEmpty ? '?' : initial[0].toUpperCase(), style: const TextStyle(color: Colors.white)),
          ),
          if (acc != null)
            Positioned(
              right: -2, bottom: -2,
              child: Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                    color: Color(acc.color), shape: BoxShape.circle, border: Border.all(color: Colors.black, width: 2)),
              ),
            ),
        ]),
        title: Row(children: [
          Expanded(child: Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold))),
          Text(shortDate(mail.date),
              style: TextStyle(fontSize: 12, fontWeight: bold, color: unread ? Colors.white : Colors.white54)),
        ]),
        subtitle: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mail.subject,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold, color: Colors.white)),
              Text(mail.snippet,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54)),
            ]),
          ),
          IconButton(
            icon: Icon(mail.starred ? Icons.star : Icons.star_border,
                color: mail.starred ? Colors.amber : Colors.white38),
            onPressed: () => s.mutate(mail, (m) => m.starred = !m.starred),
          ),
        ]),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final VoidCallback? onPick;
  const _Sidebar({this.onPick});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<MailStore>();
    Widget item(IconData icon, String label, Folder f, {int? count}) => ListTile(
          leading: Icon(icon),
          title: Text(label),
          trailing: count != null && count > 0 ? Text('$count', style: const TextStyle(fontWeight: FontWeight.w700)) : null,
          selected: s.folder == f,
          selectedTileColor: const Color(0xFF1E2A3D),
          shape: const StadiumBorder(),
          onTap: () {
            s.setFolder(f, acc: s.accountFilter);
            onPick?.call();
          },
        );
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(12), children: [
        const Padding(
          padding: EdgeInsets.all(12),
          child: Row(children: [
            Icon(Icons.mail, color: Color(0xFF8AB4F8), size: 28),
            SizedBox(width: 10),
            Text('UniMail', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
          ]),
        ),
        item(Icons.inbox, 'Inbox', Folder.inbox, count: s.unread(acc: s.accountFilter)),
        item(Icons.star_border, 'Starred', Folder.starred),
        item(Icons.send_outlined, 'Sent', Folder.sent),
        item(Icons.archive_outlined, 'Archive', Folder.archive),
        item(Icons.delete_outline, 'Trash', Folder.trash),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text('ACCOUNTS', style: TextStyle(fontSize: 12, color: Colors.white38, letterSpacing: 1)),
        ),
        ListTile(
          leading: const Icon(Icons.all_inbox),
          title: const Text('All accounts'),
          selected: s.accountFilter == null,
          selectedTileColor: const Color(0xFF1E2A3D),
          shape: const StadiumBorder(),
          onTap: () {
            s.setFolder(s.folder);
            onPick?.call();
          },
        ),
        for (final a in s.accounts)
          ListTile(
            leading: CircleAvatar(backgroundColor: Color(a.color), radius: 8),
            title: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(a.email, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Text('${s.unread(acc: a.id)}'),
            selected: s.accountFilter == a.id,
            selectedTileColor: const Color(0xFF1E2A3D),
            shape: const StadiumBorder(),
            onTap: () {
              s.setFolder(s.folder, acc: a.id);
              onPick?.call();
            },
          ),
        if (s.domains.isNotEmpty) ...[
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('DOMAINS', style: TextStyle(fontSize: 12, color: Colors.white38, letterSpacing: 1)),
          ),
          for (final d in s.domains)
            ListTile(
              leading: const Icon(Icons.language),
              title: Text(d, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Text('${s.unread(acc: s.accountFilter, domain: d)}'),
              selected: s.domainFilter == d,
              selectedTileColor: const Color(0xFF1E2A3D),
              shape: const StadiumBorder(),
              onTap: () {
                s.setDomain(s.domainFilter == d ? null : d);
                onPick?.call();
              },
            ),
          const Divider(),
        ],
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: const Text('Manage accounts'),
          onTap: () {
            onPick?.call();
            Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountsScreen()));
          },
        ),
      ]),
    );
  }
}
