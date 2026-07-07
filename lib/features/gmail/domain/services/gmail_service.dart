/// Purpose: AI-callable Gmail façade. UI and the AI layer call these.
/// Responsibilities: Define the Gmail action surface (list/read/send).
/// Dependencies: domain entity/commands + core Result. No googleapis types here.
library;

import '../../../../core/result/result.dart';
import '../commands/email_commands.dart';
import '../entities/email_message.dart';

abstract interface class GmailService {
  /// List recent inbox messages (most recent first), optionally filtered by a
  /// Gmail search [query] (e.g. 'from:alex is:unread').
  Future<Result<List<EmailMessage>>> listInbox({int maxResults, String? query});

  /// List messages the user has sent (most recent first), optionally filtered.
  Future<Result<List<EmailMessage>>> listSent({int maxResults, String? query});

  /// Fetch a single message including its plain-text body.
  Future<Result<EmailMessage>> getMessage(String id);

  /// Send an email from the user's account.
  Future<Result<void>> sendEmail(SendEmailCommand command);

  /// Send a threaded reply to message [messageId] (same Gmail conversation).
  Future<Result<void>> replyToEmail(String messageId, String body);
}
