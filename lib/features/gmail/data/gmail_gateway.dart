/// Purpose: Raw I/O against the Gmail API ("gateway").
/// Responsibilities: List inbox, fetch a message body, send a message. Map DTOs
/// → [EmailMessage] and build RFC-822 raw messages. No UI, no business rules.
/// Dependencies: googleapis Gmail, GoogleApiClient.
library;

import 'dart:convert';
import 'dart:io';

import 'package:googleapis/gmail/v1.dart' as gmail;

import '../../../../core/google/google_api_client.dart';
import '../../../../core/google/google_scopes.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/email_commands.dart';
import '../domain/entities/email_message.dart';

class GmailGateway {
  GmailGateway(this._apiClient);

  final GoogleApiClient _apiClient;

  static const String _me = 'me';

  /// Lists recent inbox messages (metadata only), optionally filtered.
  Future<Result<List<EmailMessage>>> listInbox(int maxResults, String? query) =>
      _listMailbox('in:inbox', maxResults, query);

  /// Lists messages the user has sent (most recent first).
  Future<Result<List<EmailMessage>>> listSent(int maxResults, String? query) =>
      _listMailbox('in:sent', maxResults, query);

  /// Shared lister for any Gmail mailbox/search [scope] (e.g. 'in:inbox',
  /// 'in:sent'). Fetches metadata headers concurrently and maps to entities.
  Future<Result<List<EmailMessage>>> _listMailbox(
      String scope, int maxResults, String? query) {
    return _withApi((api) async {
      final q = (query == null || query.trim().isEmpty)
          ? scope
          : '$scope ${query.trim()}';
      final list = await api.users.messages.list(
        _me,
        maxResults: maxResults,
        q: q,
      );
      final refs = list.messages ?? const <gmail.Message>[];
      // Fetch each message's headers + snippet concurrently.
      final messages = await Future.wait(refs.map((ref) async {
        final full = await api.users.messages.get(
          _me,
          ref.id!,
          format: 'metadata',
          metadataHeaders: ['From', 'To', 'Subject', 'Date'],
        );
        return _toEntity(full, includeBody: false);
      }));
      return Success(messages.whereType<EmailMessage>().toList());
    });
  }

  /// Fetches one message with its plain-text body.
  Future<Result<EmailMessage>> getMessage(String id) {
    return _withApi((api) async {
      final full = await api.users.messages.get(_me, id, format: 'full');
      final entity = _toEntity(full, includeBody: true);
      if (entity == null) {
        return const Err(UnknownFailure('Message could not be read.'));
      }
      return Success(entity);
    });
  }

  /// Sends an email built from [command] (with an optional file attachment).
  Future<Result<void>> send(SendEmailCommand command) {
    return _withApi((api) async {
      final raw = command.hasAttachment
          ? await _buildRawWithAttachment(command)
          : _buildRawMessage(command);
      await api.users.messages.send(gmail.Message(raw: raw), _me);
      return const Success(null);
    });
  }

  /// Sends [body] as a proper threaded reply to message [messageId]: same Gmail
  /// thread, "Re:" subject, and In-Reply-To/References headers.
  Future<Result<void>> reply(String messageId, String body) {
    return _withApi((api) async {
      final original = await api.users.messages.get(
        _me,
        messageId,
        format: 'metadata',
        metadataHeaders: ['From', 'Subject', 'Message-ID', 'References'],
      );
      final headers =
          original.payload?.headers ?? const <gmail.MessagePartHeader>[];
      String header(String name) {
        for (final h in headers) {
          if ((h.name ?? '').toLowerCase() == name.toLowerCase()) {
            return h.value ?? '';
          }
        }
        return '';
      }

      final to = _extractAddress(header('From'));
      if (to.isEmpty) {
        return const Err(
            ValidationFailure('Could not determine who to reply to.'));
      }
      final subject = header('Subject');
      final replySubject =
          subject.toLowerCase().startsWith('re:') ? subject : 'Re: $subject';
      final originalMessageId = header('Message-ID');
      final references = header('References');
      final newReferences = references.isEmpty
          ? originalMessageId
          : '$references $originalMessageId';

      final raw = StringBuffer()
        ..write('To: $to\r\n')
        ..write('Subject: $replySubject\r\n');
      if (originalMessageId.isNotEmpty) {
        raw.write('In-Reply-To: $originalMessageId\r\n');
      }
      if (newReferences.isNotEmpty) {
        raw.write('References: $newReferences\r\n');
      }
      raw
        ..write('Content-Type: text/plain; charset="UTF-8"\r\n')
        ..write('\r\n')
        ..write(body);

      final encoded = base64Url.encode(utf8.encode(raw.toString()));
      await api.users.messages.send(
        gmail.Message(raw: encoded, threadId: original.threadId),
        _me,
      );
      return const Success(null);
    });
  }

  String _extractAddress(String from) {
    final match = RegExp(r'<([^>]+)>').firstMatch(from);
    if (match != null) return match.group(1)!.trim();
    return from.trim();
  }

  // --- helpers ---------------------------------------------------------------

  Future<Result<T>> _withApi<T>(
    Future<Result<T>> Function(gmail.GmailApi api) action,
  ) async {
    final clientResult = await _apiClient.authenticatedClient(
        const [GoogleScopes.gmailReadonly, GoogleScopes.gmailSend]);
    switch (clientResult) {
      case Err(:final failure):
        return Err(failure);
      case Success(:final value):
        try {
          return await action(gmail.GmailApi(value));
        } catch (e) {
          return Err(NetworkFailure('Gmail API error: $e'));
        }
    }
  }

  EmailMessage? _toEntity(gmail.Message message, {required bool includeBody}) {
    final id = message.id;
    if (id == null) return null;

    final headers = message.payload?.headers ?? const <gmail.MessagePartHeader>[];
    String header(String name) {
      for (final h in headers) {
        if ((h.name ?? '').toLowerCase() == name.toLowerCase()) {
          return h.value ?? '';
        }
      }
      return '';
    }

    DateTime? date;
    final internal = message.internalDate;
    if (internal != null) {
      final ms = int.tryParse(internal);
      if (ms != null) date = DateTime.fromMillisecondsSinceEpoch(ms);
    }

    return EmailMessage(
      id: id,
      from: header('From'),
      to: header('To'),
      subject: header('Subject').isEmpty ? '(no subject)' : header('Subject'),
      snippet: _decodeEntities(message.snippet ?? ''),
      date: date,
      body: includeBody ? _extractBody(message.payload) : null,
    );
  }

  /// Extracts a readable plain-text body. Prefers a real text/plain part, but
  /// some senders stuff HTML into text/plain (or send HTML only) — so any HTML,
  /// wherever it comes from, is converted to text rather than shown raw.
  String _extractBody(gmail.MessagePart? part) {
    if (part == null) return '';
    final plain = _findPart(part, 'text/plain');
    if (plain != null && plain.trim().isNotEmpty && !_looksLikeHtml(plain)) {
      return plain.replaceAll('\r\n', '\n').trim();
    }
    final html = _findPart(part, 'text/html');
    if (html != null && html.trim().isNotEmpty) return _htmlToText(html);
    // Last resort: a "plain" part that was actually HTML.
    if (plain != null) return _htmlToText(plain);
    return '';
  }

  bool _looksLikeHtml(String s) => RegExp(
        r'<(table|div|p|br|html|body|td|tr|span|a|img|style|head)\b',
        caseSensitive: false,
      ).hasMatch(s);

  /// Converts an HTML body to readable plain text: drops style/script/comments,
  /// turns block-level tags into line breaks, strips remaining tags, decodes
  /// entities, and collapses runaway whitespace.
  String _htmlToText(String html) {
    var s = html;
    s = s.replaceAll(
        RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false), '');
    s = s.replaceAll(
        RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    // Block-ish boundaries become newlines so paragraphs don't run together.
    s = s.replaceAll(
        RegExp(r'<(br|/p|/div|/tr|/li|/h[1-6])[^>]*>', caseSensitive: false),
        '\n');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = _decodeEntities(s);
    s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
    s = s.replaceAll(RegExp(r' *\n *'), '\n');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }

  /// Decodes the HTML entities common in email (named + numeric).
  String _decodeEntities(String s) {
    var out = s
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&hellip;', '…')
        .replaceAll('&rsquo;', '’')
        .replaceAll('&lsquo;', '‘')
        .replaceAll('&trade;', '™')
        .replaceAll('&copy;', '©')
        .replaceAll('&reg;', '®');
    // Numeric entities, e.g. &#8217; or &#x2019;
    out = out.replaceAllMapped(RegExp(r'&#(x?[0-9a-fA-F]+);'), (m) {
      final raw = m.group(1)!;
      final code = raw.startsWith('x')
          ? int.tryParse(raw.substring(1), radix: 16)
          : int.tryParse(raw);
      return code == null ? m.group(0)! : String.fromCharCode(code);
    });
    return out;
  }

  String? _findPart(gmail.MessagePart part, String mimeType) {
    if ((part.mimeType ?? '') == mimeType && part.body?.data != null) {
      return _decode(part.body!.data!);
    }
    for (final child in part.parts ?? const <gmail.MessagePart>[]) {
      final found = _findPart(child, mimeType);
      if (found != null) return found;
    }
    return null;
  }

  String _decode(String data) {
    try {
      return utf8.decode(base64Url.decode(base64Url.normalize(data)));
    } catch (_) {
      return '';
    }
  }

  String _buildRawMessage(SendEmailCommand command) {
    final raw = 'To: ${command.to}\r\n'
        'Subject: ${command.subject}\r\n'
        'Content-Type: text/plain; charset="UTF-8"\r\n'
        '\r\n'
        '${command.body}';
    return base64Url.encode(utf8.encode(raw));
  }

  /// Builds a multipart/mixed message with one file attachment (RFC 2045).
  Future<String> _buildRawWithAttachment(SendEmailCommand command) async {
    final file = File(command.attachmentPath!);
    final bytes = await file.readAsBytes();
    final fileName = command.attachmentName ?? 'attachment';
    final contentType = _guessMime(fileName);
    const boundary = 'sophie_boundary_8f2a1c';

    // base64, wrapped at 76 chars per line for MIME compatibility.
    final encoded = base64.encode(bytes);
    final wrapped = StringBuffer();
    for (var i = 0; i < encoded.length; i += 76) {
      wrapped.writeln(
          encoded.substring(i, i + 76 > encoded.length ? encoded.length : i + 76));
    }

    final raw = StringBuffer()
      ..write('To: ${command.to}\r\n')
      ..write('Subject: ${command.subject}\r\n')
      ..write('MIME-Version: 1.0\r\n')
      ..write('Content-Type: multipart/mixed; boundary="$boundary"\r\n')
      ..write('\r\n')
      ..write('--$boundary\r\n')
      ..write('Content-Type: text/plain; charset="UTF-8"\r\n')
      ..write('\r\n')
      ..write('${command.body}\r\n')
      ..write('--$boundary\r\n')
      ..write('Content-Type: $contentType; name="$fileName"\r\n')
      ..write('Content-Disposition: attachment; filename="$fileName"\r\n')
      ..write('Content-Transfer-Encoding: base64\r\n')
      ..write('\r\n')
      ..write(wrapped.toString())
      ..write('\r\n--$boundary--');

    return base64Url.encode(utf8.encode(raw.toString()));
  }

  String _guessMime(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.pdf')) return 'application/pdf';
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    if (n.endsWith('.gif')) return 'image/gif';
    if (n.endsWith('.mp4')) return 'video/mp4';
    if (n.endsWith('.mov')) return 'video/quicktime';
    if (n.endsWith('.txt')) return 'text/plain';
    if (n.endsWith('.csv')) return 'text/csv';
    if (n.endsWith('.doc')) return 'application/msword';
    if (n.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    return 'application/octet-stream';
  }
}
