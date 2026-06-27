/// Purpose: The AI layer. Runs the Claude tool-use loop and routes tool calls
/// to the existing CalendarService/CalendarActions — the seam the whole app was
/// designed around. By texting, the user reads and writes their calendar.
/// Responsibilities: Maintain conversation state, build the system prompt,
/// execute tools, loop until Claude finishes.
/// Dependencies: flutter_riverpod, AnthropicClient, calendar/document providers,
/// DeviceTimezone.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/providers/google_providers.dart';
import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../calendar/domain/commands/calendar_commands.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../documents/domain/commands/document_commands.dart';
import '../../documents/presentation/document_providers.dart';
import '../../gmail/domain/commands/email_commands.dart';
import '../../gmail/presentation/gmail_providers.dart';
import '../../personalization/domain/user_profile.dart';
import '../../personalization/presentation/personalization_providers.dart';
import '../../tasks/domain/commands/task_commands.dart';
import '../../tasks/presentation/task_providers.dart';
import 'anthropic_client.dart';
import 'calendar_tools.dart';
import 'document_tools.dart';
import 'gmail_tools.dart';
import 'memory_tools.dart';
import 'task_tools.dart';

/// Shared Claude client (proxy/direct), used by the orchestrator and the email
/// monitor.
final anthropicClientProvider = Provider<AnthropicClient>(
  (ref) => AnthropicClient(ref.watch(firebaseAuthProvider)),
);

/// Whether the assistant is mid-request (drives the typing indicator).
final assistantSendingProvider = StateProvider<bool>((ref) => false);

/// A pending approval request for a mutating action. The UI watches this,
/// shows the [summary], and completes [decision] with the user's choice.
class AssistantConfirmation {
  AssistantConfirmation(this.summary, this.decision);
  final String summary;
  final Completer<bool> decision;
}

/// Non-null while the assistant is waiting for the user to approve an action.
final assistantConfirmationProvider =
    StateProvider<AssistantConfirmation?>((ref) => null);

/// The stateful assistant orchestrator (holds the Claude conversation).
final assistantOrchestratorProvider =
    Provider<AssistantOrchestrator>((ref) => AssistantOrchestrator(ref));

class AssistantOrchestrator {
  AssistantOrchestrator(this._ref);

  final Ref _ref;

  /// Talks to Sophie's Claude proxy using the signed-in user's Firebase token.
  late final AnthropicClient _client = _ref.read(anthropicClientProvider);

  /// Claude-format conversation history (user/assistant turns + tool results).
  final List<Map<String, dynamic>> _messages = [];

  static const int _maxToolRounds = 6;

  /// Sends [userText] (and optionally an attached image) to Claude, executing
  /// any tool calls, and returns the final assistant text (or a typed failure).
  Future<Result<String>> send(
    String userText, {
    Uint8List? imageBytes,
    String? imageMediaType,
  }) async {
    if (imageBytes != null) {
      _messages.add({
        'role': 'user',
        'content': [
          {
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': imageMediaType ?? 'image/jpeg',
              'data': base64Encode(imageBytes),
            },
          },
          if (userText.isNotEmpty) {'type': 'text', 'text': userText},
        ],
      });
    } else {
      _messages.add({'role': 'user', 'content': userText});
    }
    final system = await _buildSystemPrompt();

    for (var round = 0; round < _maxToolRounds; round++) {
      // Telemetry records only that an AI request happened + its outcome — never
      // the prompt or response.
      final result =
          await _ref.read(telemetryServiceProvider).track('ai.message', () {
        return _client.createMessage(
          system: system,
          messages: _messages,
          tools: [
            ...taskTools,
            ...calendarTools,
            ...documentTools,
            ...gmailTools,
            ...memoryTools,
          ],
        );
      });

      switch (result) {
        case Err(:final failure):
          return Err(failure);
        case Success(:final value):
          // Echo Claude's turn back verbatim (required for the tool loop).
          _messages.add({'role': 'assistant', 'content': value.content});
          _ref.read(tokenUsageProvider).record(
              model: value.model,
              input: value.inputTokens,
              output: value.outputTokens);
          unawaited(_ref.read(usageMetricsServiceProvider).recordUsage(
                model: value.model,
                input: value.inputTokens,
                output: value.outputTokens,
                now: DateTime.now(),
              ));

          if (value.stopReason != 'tool_use') {
            return Success(_extractText(value.content));
          }

          final toolResults = <Map<String, dynamic>>[];
          for (final block in value.content) {
            if (block is Map && block['type'] == 'tool_use') {
              final (output, isError) = await _runTool(
                block['name'] as String,
                (block['input'] as Map).cast<String, dynamic>(),
              );
              toolResults.add({
                'type': 'tool_result',
                'tool_use_id': block['id'],
                'content': output,
                if (isError) 'is_error': true,
              });
            }
          }
          _messages.add({'role': 'user', 'content': toolResults});
      }
    }

    return const Err(
        UnknownFailure('Assistant stopped after too many tool steps.'));
  }

  /// Tools that change the user's data — each requires explicit approval.
  static const Set<String> _mutatingTools = {
    'create_task',
    'complete_task',
    'delete_task',
    'create_event',
    'update_event',
    'delete_event',
    'create_document',
    'append_to_document',
    'send_email',
    'reply_to_email',
  };

  /// Executes one tool call. Returns (result text, isError). Mutating tools are
  /// gated behind explicit user approval.
  Future<(String, bool)> _runTool(
      String name, Map<String, dynamic> input) async {
    if (_mutatingTools.contains(name)) {
      final approved = await _requestApproval(_actionSummary(name, input));
      if (!approved) {
        return ('The user declined this action. Do not retry it.', false);
      }
    }
    try {
      switch (name) {
        case 'list_tasks':
          return await _listTasks(input);
        case 'create_task':
          return await _createTask(input);
        case 'complete_task':
          return await _completeTask(input);
        case 'delete_task':
          return await _deleteTask(input);
        case 'list_events':
          return await _listEvents(input);
        case 'create_event':
          return await _createEvent(input);
        case 'update_event':
          return await _updateEvent(input);
        case 'delete_event':
          return await _deleteEvent(input);
        case 'list_documents':
          return await _listDocuments(input);
        case 'create_document':
          return await _createDocument(input);
        case 'append_to_document':
          return await _appendToDocument(input);
        case 'list_emails':
          return await _listEmails(input);
        case 'read_email':
          return await _readEmail(input);
        case 'send_email':
          return await _sendEmail(input);
        case 'reply_to_email':
          return await _replyEmail(input);
        case 'remember':
          return await _remember(input);
        default:
          return ('Unknown tool: $name', true);
      }
    } catch (e) {
      return ('Tool error: $e', true);
    }
  }

  /// Surfaces a confirmation request to the UI and awaits the user's decision.
  Future<bool> _requestApproval(String summary) async {
    final completer = Completer<bool>();
    _ref.read(assistantConfirmationProvider.notifier).state =
        AssistantConfirmation(summary, completer);
    final approved = await completer.future;
    _ref.read(assistantConfirmationProvider.notifier).state = null;
    return approved;
  }

  /// Human-readable description of a mutating action for the approval prompt.
  String _actionSummary(String name, Map<String, dynamic> input) {
    String s(String key) => (input[key] ?? '').toString();
    switch (name) {
      case 'create_task':
        return 'Add task "${s('title')}".';
      case 'complete_task':
        return 'Mark a task as done.';
      case 'delete_task':
        return 'Delete a task.';
      case 'create_event':
        return 'Create calendar event "${s('title')}" starting ${s('start')}.';
      case 'update_event':
        return 'Update calendar event to "${s('title')}" at ${s('start')}.';
      case 'delete_event':
        return 'Delete a calendar event.';
      case 'create_document':
        return 'Create a Google Doc titled "${s('title')}".';
      case 'append_to_document':
        return 'Add text to a Google Doc.';
      case 'send_email':
        return 'Send an email to ${s('to')} — subject: "${s('subject')}".';
      case 'reply_to_email':
        return 'Reply in the email thread: "${s('body')}".';
      default:
        return 'Perform: $name.';
    }
  }

  Future<(String, bool)> _listTasks(Map<String, dynamic> input) async {
    final result = await _ref.read(taskServiceProvider).listTasks();
    return result.fold(
      (tasks) {
        final data = [
          for (final t in tasks)
            {
              'id': t.id,
              'title': t.title,
              'done': t.done,
              if (t.dueAt != null) 'due': t.dueAt!.toIso8601String(),
              if (t.category != null) 'category': t.category,
            },
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _createTask(Map<String, dynamic> input) async {
    final due = input['due_date'];
    final command = CreateTaskCommand(
      title: input['title'] as String,
      category: input['category'] as String?,
      dueAt: (due is String && due.isNotEmpty) ? DateTime.tryParse(due) : null,
    );
    final result = await _ref.read(taskActionsProvider).create(command);
    return result.fold(
      (task) => ('Added task "${task.title}".', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _completeTask(Map<String, dynamic> input) async {
    final result = await _ref
        .read(taskActionsProvider)
        .setDone(input['task_id'] as String, true);
    return result.fold(
      (_) => ('Marked the task done.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _deleteTask(Map<String, dynamic> input) async {
    final result =
        await _ref.read(taskActionsProvider).delete(input['task_id'] as String);
    return result.fold(
      (_) => ('Deleted the task.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _listEvents(Map<String, dynamic> input) async {
    final start = DateTime.parse(input['start'] as String);
    final end = DateTime.parse(input['end'] as String);
    final result =
        await _ref.read(calendarServiceProvider).eventsInRange(start, end);
    return result.fold(
      (events) {
        final data = [
          for (final e in events)
            {
              'id': e.id,
              'title': e.title,
              'start': e.start.toIso8601String(),
              'end': e.end.toIso8601String(),
              'all_day': e.allDay,
              if (e.location != null) 'location': e.location,
            }
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _createEvent(Map<String, dynamic> input) async {
    final command = CreateEventCommand(
      title: input['title'] as String,
      start: DateTime.parse(input['start'] as String),
      end: DateTime.parse(input['end'] as String),
      allDay: input['all_day'] as bool? ?? false,
      location: input['location'] as String?,
      description: input['description'] as String?,
    );
    final result = await _ref.read(calendarActionsProvider).add(command);
    return result.fold(
      (event) => ('Created "${event.title}" (id ${event.id}).', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _updateEvent(Map<String, dynamic> input) async {
    final command = UpdateEventCommand(
      eventId: input['event_id'] as String,
      title: input['title'] as String,
      start: DateTime.parse(input['start'] as String),
      end: DateTime.parse(input['end'] as String),
      allDay: input['all_day'] as bool? ?? false,
      location: input['location'] as String?,
      description: input['description'] as String?,
    );
    final result = await _ref.read(calendarActionsProvider).update(command);
    return result.fold(
      (event) => ('Updated "${event.title}".', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _deleteEvent(Map<String, dynamic> input) async {
    final result = await _ref
        .read(calendarActionsProvider)
        .delete(input['event_id'] as String);
    return result.fold(
      (_) => ('Deleted.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _listDocuments(Map<String, dynamic> input) async {
    final query = input['query'] as String?;
    final result =
        await _ref.read(documentServiceProvider).listDocuments(query: query);
    return result.fold(
      (docs) {
        final data = [
          for (final d in docs)
            {'id': d.id, 'title': d.title, 'url': d.openUrl},
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _createDocument(Map<String, dynamic> input) async {
    final command = CreateDocumentCommand(
      title: input['title'] as String,
      content: input['content'] as String?,
    );
    final result = await _ref.read(documentActionsProvider).create(command);
    return result.fold(
      (doc) => ('Created doc "${doc.title}" — ${doc.openUrl}', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _appendToDocument(Map<String, dynamic> input) async {
    final result = await _ref.read(documentActionsProvider).append(
          input['document_id'] as String,
          input['text'] as String,
        );
    return result.fold(
      (_) => ('Appended to the document.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _listEmails(Map<String, dynamic> input) async {
    final result = await _ref.read(gmailServiceProvider).listInbox(
          query: input['query'] as String?,
          maxResults: (input['max_results'] as int?) ?? 20,
        );
    return result.fold(
      (emails) {
        final data = [
          for (final e in emails)
            {
              'id': e.id,
              'from': e.from,
              'subject': e.subject,
              'snippet': e.snippet,
            },
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _readEmail(Map<String, dynamic> input) async {
    final result = await _ref
        .read(gmailServiceProvider)
        .getMessage(input['message_id'] as String);
    return result.fold(
      (email) => (
        jsonEncode({
          'from': email.from,
          'subject': email.subject,
          'body': email.body ?? email.snippet,
        }),
        false
      ),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _sendEmail(Map<String, dynamic> input) async {
    final result = await _ref.read(gmailActionsProvider).send(SendEmailCommand(
          to: input['to'] as String,
          subject: input['subject'] as String? ?? '',
          body: input['body'] as String? ?? '',
        ));
    return result.fold(
      (_) => ('Email sent to ${input['to']}.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _replyEmail(Map<String, dynamic> input) async {
    final result = await _ref.read(gmailActionsProvider).reply(
          input['message_id'] as String,
          input['body'] as String? ?? '',
        );
    return result.fold(
      (_) => ('Reply sent.', false),
      (failure) => (failure.message, true),
    );
  }

  /// Saves a durable fact/preference (memory). Not approval-gated — it's internal
  /// app state, not a change to the user's calendar/email/docs.
  Future<(String, bool)> _remember(Map<String, dynamic> input) async {
    final note = (input['note'] ?? '').toString().trim();
    if (note.isEmpty) return ('Nothing to remember.', true);
    await _ref.read(personalizationStoreProvider).addMemory(note);
    return ('Remembered: $note', false);
  }

  String _extractText(List<dynamic> content) {
    final buffer = StringBuffer();
    for (final block in content) {
      if (block is Map && block['type'] == 'text') {
        buffer.write(block['text']);
      }
    }
    final text = buffer.toString().trim();
    return text.isEmpty ? 'Done.' : text;
  }

  Future<String> _buildSystemPrompt() async {
    final timezone = await _ref.read(deviceTimezoneProvider).name();
    final now = DateTime.now();
    final store = _ref.read(personalizationStoreProvider);
    final profile = await store.loadProfile();
    final memories = await store.loadMemories();

    return '''
You are Sophie, an AI assistant embedded in a personal productivity app. You can
manage the user's to-do tasks (list_tasks, create_task, complete_task,
delete_task — use these for "remind me to…"/"I need to…" items that are tasks,
not calendar events), their Google Calendar (list_events, create_event,
update_event, delete_event), their Google Docs (list_documents, create_document,
append_to_document), and their Gmail (list_emails, read_email, send_email,
reply_to_email). Use reply_to_email to answer an existing message in-thread, and
send_email only for brand-new emails.

${_personalizationSection(profile, memories)}

Before any action that creates, edits, deletes, or sends something, first tell
the user in one short sentence exactly what you are about to do, then perform it.
The app will pop up an approval prompt for those actions — if the user declines,
acknowledge it and do not retry. Read-only lookups (listing/reading) need no
announcement.

When you learn a durable preference or fact about the user (how they like things
done, key people, recurring routines), call the remember tool to save it for
future conversations. Don't remember one-off details.

The user can attach an image (e.g. a photo of a flyer, whiteboard, or receipt).
Read it and act on it — for example, extract an event's details to create a
calendar event, or pull out information they ask about.

Current local date and time: ${now.toIso8601String()} (timezone: $timezone).
Resolve relative times ("tomorrow", "next Tuesday at 3pm", "in an hour") against
that current time, and pass concrete ISO 8601 local datetimes to the tools.

To edit or delete an event, first call list_events to find its id and current
fields. update_event replaces every field, so include the existing values you
are not changing.

After acting, briefly confirm what you did in the user's local timezone. If a
request is ambiguous (e.g. which of several events), ask a short clarifying
question instead of guessing.''';
  }

  String _personalizationSection(UserProfile? profile, List<String> memories) {
    final b = StringBuffer();
    if (profile != null) {
      b.writeln('About the user:');
      if (profile.name.isNotEmpty) b.writeln('- Name: ${profile.name}');
      if (profile.role.isNotEmpty) b.writeln('- Context: ${profile.role}');
      if (profile.focus.isNotEmpty) {
        b.writeln('- Wants help with: ${profile.focus.join('; ')}');
      }
      if (profile.goals.isNotEmpty) {
        b.writeln('- Specific notes: ${profile.goals}');
      }
      if (profile.tone.isNotEmpty) {
        b.writeln('- Preferred style: ${profile.tone} (match this tone).');
      }
    }
    if (memories.isNotEmpty) {
      b.writeln('\nThings you have learned about the user (memory):');
      for (final m in memories) {
        b.writeln('- $m');
      }
    }
    if (b.isEmpty) return 'You do not know much about this user yet.';
    return b.toString().trim();
  }
}
