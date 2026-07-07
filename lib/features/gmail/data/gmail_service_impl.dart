/// Purpose: Concrete [GmailService] delegating to [GmailGateway].
/// Responsibilities: Apply app-level validation; keep the gateway free of policy.
/// Dependencies: GmailGateway (injected).
library;

import '../../../../core/result/failure.dart';
import '../../../../core/result/result.dart';
import '../domain/commands/email_commands.dart';
import '../domain/entities/email_message.dart';
import '../domain/services/gmail_service.dart';
import 'gmail_gateway.dart';

class GmailServiceImpl implements GmailService {
  GmailServiceImpl(this._gateway);

  final GmailGateway _gateway;

  @override
  Future<Result<List<EmailMessage>>> listInbox(
      {int maxResults = 20, String? query}) {
    return _gateway.listInbox(maxResults.clamp(1, 50), query);
  }

  @override
  Future<Result<List<EmailMessage>>> listSent(
      {int maxResults = 20, String? query}) {
    return _gateway.listSent(maxResults.clamp(1, 50), query);
  }

  @override
  Future<Result<EmailMessage>> getMessage(String id) {
    if (id.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing message id.')));
    }
    return _gateway.getMessage(id);
  }

  @override
  Future<Result<void>> sendEmail(SendEmailCommand command) {
    if (!command.to.contains('@')) {
      return Future.value(
          const Err(ValidationFailure('A valid recipient email is required.')));
    }
    if (command.subject.trim().isEmpty &&
        command.body.trim().isEmpty &&
        !command.hasAttachment) {
      return Future.value(
          const Err(ValidationFailure('Email subject or body is required.')));
    }
    return _gateway.send(command);
  }

  @override
  Future<Result<void>> replyToEmail(String messageId, String body) {
    if (messageId.isEmpty) {
      return Future.value(const Err(ValidationFailure('Missing message id.')));
    }
    if (body.trim().isEmpty) {
      return Future.value(const Err(ValidationFailure('Reply body is empty.')));
    }
    return _gateway.reply(messageId, body);
  }
}
