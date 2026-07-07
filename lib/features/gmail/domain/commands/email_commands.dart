/// Purpose: Serializable command for sending an email. UI and AI both build it.
/// Responsibilities: Carry validated intent for a send.
/// Dependencies: none (pure Dart).
library;

class SendEmailCommand {
  const SendEmailCommand({
    required this.to,
    required this.subject,
    required this.body,
    this.attachmentPath,
    this.attachmentName,
  });

  final String to;
  final String subject;
  final String body;

  /// Optional single file attachment (absolute path + display name).
  final String? attachmentPath;
  final String? attachmentName;

  bool get hasAttachment => attachmentPath != null;

  Map<String, dynamic> toJson() => {'to': to, 'subject': subject, 'body': body};
}
