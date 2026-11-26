enum AccountType { resend, imap }

class Account {
  final String id;
  final AccountType type;
  final String label;
  final String email;
  final int color;
  // Resend
  final String apiKey;
  // IMAP/SMTP
  final String imapHost, smtpHost, username, password;
  final int imapPort, smtpPort;

  Account({
    required this.id,
    required this.type,
    required this.label,
    required this.email,
    required this.color,
    this.apiKey = '',
    this.imapHost = '',
    this.imapPort = 993,
    this.smtpHost = '',
    this.smtpPort = 465,
    this.username = '',
    this.password = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'label': label,
        'email': email,
        'color': color,
        'apiKey': apiKey,
        'imapHost': imapHost,
        'imapPort': imapPort,
        'smtpHost': smtpHost,
        'smtpPort': smtpPort,
        'username': username,
        'password': password,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'],
        type: AccountType.values.byName(j['type']),
        label: j['label'],
        email: j['email'],
        color: j['color'],
        apiKey: j['apiKey'] ?? '',
        imapHost: j['imapHost'] ?? '',
        imapPort: j['imapPort'] ?? 993,
        smtpHost: j['smtpHost'] ?? '',
        smtpPort: j['smtpPort'] ?? 465,
        username: j['username'] ?? '',
        password: j['password'] ?? '',
      );
}

enum Box { inbox, sent }

class Mail {
  final String uid; // unique across accounts: "<accountId>:<remoteId>"
  final String accountId;
  final Box box;
  final String fromName, fromEmail;
  final List<String> to;
  final String subject;
  final String text;
  final String? html;
  final DateTime date;
  final String? messageId;
  final String? inReplyTo;
  bool read;
  bool starred;
  bool archived;
  bool trashed;

  Mail({
    required this.uid,
    required this.accountId,
    required this.box,
    required this.fromName,
    required this.fromEmail,
    required this.to,
    required this.subject,
    required this.text,
    this.html,
    required this.date,
    this.messageId,
    this.inReplyTo,
    this.read = false,
    this.starred = false,
    this.archived = false,
    this.trashed = false,
  });

  /// Domain this mail belongs to: recipient domain for received mail, sender domain for sent.
  String get domain {
    final a = box == Box.sent ? fromEmail : (to.isNotEmpty ? parseAddress(to.first).$2 : '');
    final i = a.lastIndexOf('@');
    return i < 0 ? '' : a.substring(i + 1).toLowerCase();
  }

  String get sender => fromName.isNotEmpty ? fromName : fromEmail;
  String get snippet => text.replaceAll(RegExp(r'\s+'), ' ').trim();

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'accountId': accountId,
        'box': box.name,
        'fromName': fromName,
        'fromEmail': fromEmail,
        'to': to,
        'subject': subject,
        'text': text,
        'html': html,
        'date': date.toIso8601String(),
        'messageId': messageId,
        'inReplyTo': inReplyTo,
        'read': read,
        'starred': starred,
        'archived': archived,
        'trashed': trashed,
      };

  factory Mail.fromJson(Map<String, dynamic> j) => Mail(
        uid: j['uid'],
        accountId: j['accountId'],
        box: Box.values.byName(j['box']),
        fromName: j['fromName'],
        fromEmail: j['fromEmail'],
        to: List<String>.from(j['to']),
        subject: j['subject'],
        text: j['text'],
        html: j['html'],
        date: DateTime.parse(j['date']),
        messageId: j['messageId'],
        inReplyTo: j['inReplyTo'],
        read: j['read'] ?? false,
        starred: j['starred'] ?? false,
        archived: j['archived'] ?? false,
        trashed: j['trashed'] ?? false,
      );
}

class Draft {
  Account account;
  List<String> to;
  String subject;
  String body;
  String? inReplyTo;
  Draft({required this.account, this.to = const [], this.subject = '', this.body = '', this.inReplyTo});
}

/// Parses `Name <a@b.c>` or bare address.
(String, String) parseAddress(String raw) {
  final m = RegExp(r'^\s*"?([^"<]*?)"?\s*<([^>]+)>\s*$').firstMatch(raw);
  if (m != null) return (m.group(1)!.trim(), m.group(2)!.trim());
  return ('', raw.trim());
}
