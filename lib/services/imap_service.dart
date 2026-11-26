import 'dart:async';
import 'package:enough_mail/enough_mail.dart';
import '../models.dart';

/// IMAP (receive, with IDLE push) + SMTP (send) for any external mailbox.
class ImapService {
  final Account account;
  ImapClient? _idle;
  bool _stopped = false;
  ImapService(this.account);

  Future<ImapClient> _connect() async {
    final c = ImapClient(isLogEnabled: false);
    await c.connectToServer(account.imapHost, account.imapPort, isSecure: account.imapPort == 993);
    await c.login(account.username, account.password);
    return c;
  }

  Future<void> verify() async {
    final c = await _connect();
    await c.logout();
  }

  Future<List<Mail>> fetch(Box box, {int count = 40}) async {
    final c = await _connect();
    try {
      Mailbox mb;
      if (box == Box.inbox) {
        mb = await c.selectInbox();
      } else {
        final boxes = await c.listMailboxes();
        final sent = boxes.firstWhere((b) => b.isSent, orElse: () => boxes.first);
        mb = await c.selectMailbox(sent);
      }
      final total = mb.messagesExists;
      if (total == 0) return [];
      final from = (total - count + 1).clamp(1, total);
      final res = await c.fetchMessages(
          MessageSequence.fromRange(from, total), 'BODY.PEEK[] FLAGS');
      return res.messages.map((m) => _map(m, box)).toList();
    } finally {
      await c.logout();
    }
  }

  Mail _map(MimeMessage m, Box box) {
    final f = m.from?.isNotEmpty == true ? m.from!.first : null;
    return Mail(
      uid: '${account.id}:${box.name}:${m.uid ?? m.sequenceId}',
      accountId: account.id,
      box: box,
      fromName: f?.personalName ?? '',
      fromEmail: f?.email ?? '',
      to: (m.to ?? []).map((a) => a.email).toList(),
      subject: m.decodeSubject() ?? '(no subject)',
      text: m.decodeTextPlainPart() ?? '',
      html: m.decodeTextHtmlPart(),
      date: m.decodeDate() ?? DateTime.now(),
      messageId: m.getHeaderValue('message-id'),
      inReplyTo: m.getHeaderValue('in-reply-to'),
      read: m.isSeen || box == Box.sent,
    );
  }

  /// Realtime: keeps an IMAP IDLE connection open and calls [onChange] on new mail.
  Future<void> startIdle(void Function() onChange) async {
    _stopped = false;
    while (!_stopped) {
      try {
        final c = await _connect();
        _idle = c;
        await c.selectInbox();
        c.eventStream.listen((e) {
          if (e is ImapMessagesExistEvent || e is ImapFetchEvent) onChange();
        });
        while (!_stopped) {
          await c.idleStart();
          await Future.delayed(const Duration(minutes: 9)); // servers drop idle after ~29m
          await c.idleDone();
        }
      } catch (_) {
        await Future.delayed(const Duration(seconds: 30)); // reconnect backoff
      }
    }
  }

  Future<void> stop() async {
    _stopped = true;
    try {
      await _idle?.logout();
    } catch (_) {}
  }

  Future<void> send(Draft d) async {
    final c = SmtpClient('unimail', isLogEnabled: false);
    await c.connectToServer(account.smtpHost, account.smtpPort, isSecure: account.smtpPort == 465);
    await c.ehlo();
    if (account.smtpPort != 465) await c.startTls();
    await c.authenticate(account.username, account.password, AuthMechanism.plain);
    final b = MessageBuilder()
      ..from = [MailAddress(account.label, account.email)]
      ..to = d.to.map((e) => MailAddress(null, e)).toList()
      ..subject = d.subject
      ..addText(d.body);
    if (d.inReplyTo != null) {
      b.setHeader('In-Reply-To', d.inReplyTo!);
      b.setHeader('References', d.inReplyTo!);
    }
    await c.sendMessage(b.buildMimeMessage());
    await c.quit();
  }
}
