/// Purpose: Serializable command for sending an email. UI and AI both build it.
/// Responsibilities: Carry validated intent for a send.
/// Dependencies: none (pure Dart).
library;

class SendEmailCommand {
  const SendEmailCommand({
    required this.to,
    required this.subject,
    required this.body,
  });

  final String to;
  final String subject;
  final String body;

  Map<String, dynamic> toJson() => {'to': to, 'subject': subject, 'body': body};
}
