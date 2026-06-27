/// Purpose: Raw I/O against the Gmail API ("gateway").
/// Responsibilities: List inbox, fetch a message body, send a message. Map DTOs
/// → [EmailMessage] and build RFC-822 raw messages. No UI, no business rules.
/// Dependencies: googleapis Gmail, GoogleApiClient.
library;

import 'dart:convert';

import 'package:googleapis/gmail/v1.dart' as gmail;

import '../../../../core/google/google_api_client.dart';
import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/email_commands.dart';
import '../domain/entities/email_message.dart';

class GmailGateway {
  GmailGateway(this._apiClient);

  final GoogleApiClient _apiClient;

  static const String _me = 'me';

  /// Lists recent inbox messages (metadata only), optionally filtered.
  Future<Result<List<EmailMessage>>> listInbox(int maxResults, String? query) {
    return _withApi((api) async {
      final q = (query == null || query.trim().isEmpty)
          ? 'in:inbox'
          : 'in:inbox ${query.trim()}';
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
          metadataHeaders: ['From', 'Subject', 'Date'],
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

  /// Sends an email built from [command].
  Future<Result<void>> send(SendEmailCommand command) {
    return _withApi((api) async {
      final raw = _buildRawMessage(command);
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
    final clientResult = await _apiClient.authenticatedClient();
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
      subject: header('Subject').isEmpty ? '(no subject)' : header('Subject'),
      snippet: _unescape(message.snippet ?? ''),
      date: date,
      body: includeBody ? _extractBody(message.payload) : null,
    );
  }

  /// Walks the MIME tree for a text/plain part; falls back to text/html stripped.
  String _extractBody(gmail.MessagePart? part) {
    if (part == null) return '';
    final plain = _findPart(part, 'text/plain');
    if (plain != null) return plain;
    final html = _findPart(part, 'text/html');
    if (html != null) return _stripHtml(html);
    return '';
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

  String _stripHtml(String html) =>
      html.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll('&nbsp;', ' ').trim();

  String _unescape(String s) =>
      s.replaceAll('&#39;', "'").replaceAll('&quot;', '"').replaceAll('&amp;', '&');

  String _buildRawMessage(SendEmailCommand command) {
    final raw = 'To: ${command.to}\r\n'
        'Subject: ${command.subject}\r\n'
        'Content-Type: text/plain; charset="UTF-8"\r\n'
        '\r\n'
        '${command.body}';
    return base64Url.encode(utf8.encode(raw));
  }
}
