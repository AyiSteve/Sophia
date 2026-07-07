/// Purpose: Riverpod providers for the Gmail feature.
/// Responsibilities: Wire gateway + service; expose the inbox list and a send
/// action.
/// Dependencies: flutter_riverpod, google_providers, gmail data/domain.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../data/gmail_gateway.dart';
import '../data/gmail_service_impl.dart';
import '../domain/commands/email_commands.dart';
import '../domain/entities/email_message.dart';
import '../domain/services/gmail_service.dart';

final _gmailGatewayProvider = Provider<GmailGateway>(
  (ref) => GmailGateway(ref.watch(googleApiClientProvider)),
);

/// The Gmail façade implementation.
final gmailServiceProvider = Provider<GmailService>(
  (ref) => GmailServiceImpl(ref.watch(_gmailGatewayProvider)),
);

/// Recent inbox messages. Throws the [Failure] on error so it surfaces as
/// `AsyncError`.
final inboxProvider = FutureProvider.autoDispose<List<EmailMessage>>((ref) async {
  final result = await ref.watch(gmailServiceProvider).listInbox();
  return result.fold((messages) => messages, (failure) => throw failure);
});

/// Recent sent messages (the "Sent" tab). Throws the [Failure] on error.
final sentProvider = FutureProvider.autoDispose<List<EmailMessage>>((ref) async {
  final result = await ref.watch(gmailServiceProvider).listSent();
  return result.fold((messages) => messages, (failure) => throw failure);
});

/// Send action that refreshes the inbox on success.
final gmailActionsProvider =
    Provider<GmailActions>((ref) => GmailActions(ref));

class GmailActions {
  GmailActions(this._ref);

  final Ref _ref;

  Future<Result<void>> send(SendEmailCommand command) async {
    final result = await _ref.read(telemetryServiceProvider).track(
        'gmail.send', () => _ref.read(gmailServiceProvider).sendEmail(command));
    if (result.isSuccess) _refreshMailboxes();
    return result;
  }

  Future<Result<void>> reply(String messageId, String body) async {
    final result = await _ref.read(telemetryServiceProvider).track('gmail.reply',
        () => _ref.read(gmailServiceProvider).replyToEmail(messageId, body));
    if (result.isSuccess) _refreshMailboxes();
    return result;
  }

  /// Refresh both mailboxes after sending — a new message lands in Sent (and a
  /// reply may change the inbox thread).
  void _refreshMailboxes() {
    _ref.invalidate(inboxProvider);
    _ref.invalidate(sentProvider);
  }
}
