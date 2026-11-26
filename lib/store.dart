import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'notifications.dart';
import 'services/imap_service.dart';
import 'services/resend_service.dart';

enum Folder { inbox, starred, sent, archive, trash }

class MailStore extends ChangeNotifier {
  final _secure = const FlutterSecureStorage();
  final List<Account> accounts = [];
  final Map<String, Mail> _mails = {};
  final Map<String, ImapService> _idle = {};
  Timer? _timer;
  bool syncing = false;
  String? error;

  Folder folder = Folder.inbox;
  String? domainFilter; // null = every domain
  String? accountFilter; // null = all accounts in a single frame
  String query = '';

  Future<void> init({bool realtime = true}) async {
    accounts.clear();
    _mails.clear();
    final raw = await _secure.read(key: 'accounts');
    if (raw != null) {
      accounts.addAll((jsonDecode(raw) as List).map((e) => Account.fromJson(e)));
    }
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('mails');
    if (cached != null) {
      for (final j in jsonDecode(cached) as List) {
        final m = Mail.fromJson(j);
        _mails[m.uid] = m;
      }
    }
    notifyListeners();
    if (realtime) startRealtime();
  }

  /// Re-read accounts + mails written by the other isolate (UI <-> background service).
  Future<void> reload() async {
    await (await SharedPreferences.getInstance()).reload();
    await init(realtime: false);
  }

  void stopRealtime() {
    _timer?.cancel();
    _timer = null;
    for (final s in _idle.values) {
      s.stop();
    }
    _idle.clear();
  }

  // ---------- accounts ----------
  Future<void> addAccount(Account a) async {
    accounts.add(a);
    await _saveAccounts();
    notifyListeners();
    startRealtime();
  }

  Future<void> removeAccount(String id) async {
    accounts.removeWhere((a) => a.id == id);
    _mails.removeWhere((_, m) => m.accountId == id);
    await _idle.remove(id)?.stop();
    if (accountFilter == id) accountFilter = null;
    await _saveAccounts();
    await _persistMails();
    notifyListeners();
  }

  Future<void> _saveAccounts() =>
      _secure.write(key: 'accounts', value: jsonEncode(accounts.map((a) => a.toJson()).toList()));

  Account? account(String id) => accounts.where((a) => a.id == id).firstOrNull;

  // ---------- realtime ----------
  void startRealtime() {
    _timer?.cancel();
    // Resend has no push channel for clients -> short polling. IMAP uses IDLE (true push).
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => sync());
    for (final a in accounts.where((a) => a.type == AccountType.imap)) {
      if (_idle.containsKey(a.id)) continue;
      final s = ImapService(a);
      _idle[a.id] = s;
      s.startIdle(() => _syncAccount(a));
    }
    sync();
  }

  Future<void> sync() async {
    if (syncing || accounts.isEmpty) return;
    syncing = true;
    notifyListeners();
    await Future.wait(accounts.map(_syncAccount));
    syncing = false;
    notifyListeners();
  }

  Future<void> _syncAccount(Account a) async {
    try {
      final isFirstSync = !_mails.values.any((m) => m.accountId == a.id);
      final List<Mail> incoming = [];
      if (a.type == AccountType.resend) {
        final svc = ResendService(a);
        incoming.addAll(await svc.fetchInbox().catchError((_) => <Mail>[]));
        incoming.addAll(await svc.fetchSent().catchError((_) => <Mail>[]));
      } else {
        final svc = ImapService(a);
        incoming.addAll(await svc.fetch(Box.inbox));
        incoming.addAll(await svc.fetch(Box.sent).catchError((_) => <Mail>[]));
      }
      final fresh = <Mail>[];
      for (final m in incoming) {
        final old = _mails[m.uid];
        if (old == null) {
          _mails[m.uid] = m;
          if (m.box == Box.inbox && !m.read) fresh.add(m);
        } else {
          // keep local flags
          if (old.read) m.read = true;
          m.starred = old.starred;
          m.archived = old.archived;
          m.trashed = old.trashed;
          _mails[m.uid] = m;
        }
      }
      if (!isFirstSync) {
        for (final m in fresh) {
          Notifier.show(m.sender, m.subject, '${a.label}: ${m.snippet}');
        }
      }
      error = null;
      await _persistMails();
      notifyListeners();
    } catch (e) {
      error = '${a.label}: $e';
      notifyListeners();
    }
  }

  Future<void> _persistMails() async {
    final prefs = await SharedPreferences.getInstance();
    final list = _mails.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    await prefs.setString('mails', jsonEncode(list.take(600).map((m) => m.toJson()).toList()));
  }

  // ---------- querying ----------
  List<Mail> get visible {
    final q = query.toLowerCase();
    final l = _mails.values.where((m) {
      if (accountFilter != null && m.accountId != accountFilter) return false;
      if (domainFilter != null && m.domain != domainFilter) return false;
      final inFolder = switch (folder) {
        Folder.inbox => m.box == Box.inbox && !m.archived && !m.trashed,
        Folder.starred => m.starred && !m.trashed,
        Folder.sent => m.box == Box.sent && !m.trashed,
        Folder.archive => m.archived && !m.trashed,
        Folder.trash => m.trashed,
      };
      if (!inFolder) return false;
      if (q.isEmpty) return true;
      return m.subject.toLowerCase().contains(q) ||
          m.fromEmail.toLowerCase().contains(q) ||
          m.fromName.toLowerCase().contains(q) ||
          m.text.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return l;
  }

  int unread({String? acc, String? domain}) => _mails.values
      .where((m) =>
          m.box == Box.inbox && !m.read && !m.archived && !m.trashed && (acc == null || m.accountId == acc) && (domain == null || m.domain == domain))
      .length;

  /// Mails in the same conversation (same normalized subject, same account).
  List<Mail> thread(Mail m) {
    String norm(String s) => s.replaceAll(RegExp(r'^((re|fwd?):\s*)+', caseSensitive: false), '').trim().toLowerCase();
    final n = norm(m.subject);
    final l = _mails.values.where((x) => x.accountId == m.accountId && !x.trashed && norm(x.subject) == n).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return l;
  }

  // ---------- actions ----------
  void setFolder(Folder f, {String? acc}) {
    folder = f;
    accountFilter = acc;
    if (domainFilter != null && !domains.contains(domainFilter)) domainFilter = null;
    notifyListeners();
  }

  List<String> get domains {
    final d = _mails.values.where((m) => accountFilter == null || m.accountId == accountFilter).map((m) => m.domain).where((d) => d.isNotEmpty).toSet().toList()..sort();
    return d;
  }

  void setDomain(String? d) {
    domainFilter = d;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void mutate(Mail m, void Function(Mail) f) {
    f(m);
    _persistMails();
    notifyListeners();
  }

  void markAllRead() {
    for (final m in visible) {
      m.read = true;
    }
    _persistMails();
    notifyListeners();
  }

  Future<Mail> open(Mail m) async {
    var mail = m;
    final a = account(m.accountId);
    if (a != null && a.type == AccountType.resend && m.box == Box.inbox) {
      mail = await ResendService(a).hydrate(m);
      _mails[mail.uid] = mail;
    }
    mail.read = true;
    _persistMails();
    notifyListeners();
    return mail;
  }

  Future<void> send(Draft d) async {
    final a = d.account;
    if (a.type == AccountType.resend) {
      await ResendService(a).send(d);
    } else {
      await ImapService(a).send(d);
    }
    final id = '${a.id}:local:${DateTime.now().microsecondsSinceEpoch}';
    _mails[id] = Mail(
      uid: id,
      accountId: a.id,
      box: Box.sent,
      fromName: a.label,
      fromEmail: a.email,
      to: d.to,
      subject: d.subject,
      text: d.body,
      date: DateTime.now(),
      read: true,
    );
    await _persistMails();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final s in _idle.values) {
      s.stop();
    }
    super.dispose();
  }
}
