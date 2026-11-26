import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models.dart';

class ResendService {
  static const _base = 'https://api.resend.com';
  final Account account;
  ResendService(this.account);

  Map<String, String> get _h => {
        'Authorization': 'Bearer ${account.apiKey}',
        'Content-Type': 'application/json',
        'User-Agent': 'unimail/1.0',
      };

  Future<dynamic> _get(String path) async {
    final r = await http.get(Uri.parse('$_base$path'), headers: _h);
    if (r.statusCode >= 400) throw Exception('Resend ${r.statusCode}: ${r.body}');
    return jsonDecode(r.body);
  }

  /// Verifies the key by listing sent emails.
  Future<void> verify() async => _get('/emails?limit=1');

  Future<List<Mail>> fetchInbox() async {
    final list = await _get('/emails/receiving?limit=50');
    final out = <Mail>[];
    for (final e in (list['data'] as List? ?? [])) {
      final (name, addr) = parseAddress('${e['from']}');
      out.add(Mail(
        uid: '${account.id}:in:${e['id']}',
        accountId: account.id,
        box: Box.inbox,
        fromName: name,
        fromEmail: addr,
        to: List<String>.from((e['to'] as List? ?? []).map((x) => '$x')),
        subject: '${e['subject'] ?? '(no subject)'}',
        text: '${e['text'] ?? e['subject'] ?? ''}',
        html: e['html'] as String?,
        date: DateTime.tryParse('${e['created_at']}') ?? DateTime.now(),
        messageId: e['message_id'] as String?,
      ));
    }
    return out;
  }

  /// Fetch full body of a received mail when the list response lacks it.
  Future<Mail> hydrate(Mail m) async {
    if (m.html != null || m.text.length > 200) return m;
    try {
      final id = m.uid.split(':').last;
      final e = await _get('/emails/receiving/$id');
      return Mail(
        uid: m.uid, accountId: m.accountId, box: m.box, fromName: m.fromName,
        fromEmail: m.fromEmail, to: m.to, subject: m.subject,
        text: '${e['text'] ?? m.text}', html: e['html'] as String?,
        date: m.date, messageId: m.messageId, inReplyTo: m.inReplyTo,
        read: m.read, starred: m.starred, archived: m.archived, trashed: m.trashed,
      );
    } catch (_) {
      return m;
    }
  }

  Future<List<Mail>> fetchSent() async {
    final list = await _get('/emails?limit=50');
    return [
      for (final e in (list['data'] as List? ?? []))
        Mail(
          uid: '${account.id}:out:${e['id']}',
          accountId: account.id,
          box: Box.sent,
          fromName: parseAddress('${e['from']}').$1,
          fromEmail: parseAddress('${e['from']}').$2,
          to: List<String>.from((e['to'] as List? ?? []).map((x) => '$x')),
          subject: '${e['subject'] ?? '(no subject)'}',
          text: '${e['text'] ?? ''}',
          html: e['html'] as String?,
          date: DateTime.tryParse('${e['created_at']}') ?? DateTime.now(),
          read: true,
        )
    ];
  }

  Future<void> send(Draft d) async {
    final r = await http.post(
      Uri.parse('$_base/emails'),
      headers: _h,
      body: jsonEncode({
        'from': account.label.isEmpty ? account.email : '${account.label} <${account.email}>',
        'to': d.to,
        'subject': d.subject,
        'text': d.body,
        if (d.inReplyTo != null) 'headers': {'In-Reply-To': d.inReplyTo, 'References': d.inReplyTo},
      }),
    );
    if (r.statusCode >= 400) throw Exception('Send failed: ${r.body}');
  }
}
