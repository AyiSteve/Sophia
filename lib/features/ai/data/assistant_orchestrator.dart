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
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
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
import '../../location/data/location_service.dart';
import '../../plans/data/plan_store.dart';
import '../../plans/domain/entities/active_plan.dart';
import '../../personalization/data/memory_store.dart';
import '../../personalization/domain/user_memory.dart';
import '../../personalization/domain/user_profile.dart';
import '../../personalization/presentation/personalization_providers.dart';
import '../../reminders/data/reminder_scheduler.dart';
import '../../sheets/presentation/sheets_providers.dart';
import '../../tasks/domain/commands/task_commands.dart';
import '../../tasks/presentation/task_providers.dart';
import 'anthropic_client.dart';
import '../../archive/domain/archive_item.dart';
import '../../archive/presentation/archive_providers.dart';
import '../../privacy/domain/ai_access_settings.dart';
import '../../privacy/presentation/ai_access_providers.dart';
import '../../subscription/data/usage_gate.dart';
import '../domain/pending_attachment.dart';
import 'archive_tools.dart';
import 'attachment_tools.dart';
import 'calendar_tools.dart';
import 'document_tools.dart';
import 'gmail_tools.dart';
import 'memory_tools.dart';
import 'reminder_tools.dart';
import 'sheets_tools.dart';
import 'task_tools.dart';
import 'web_tools.dart';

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

  /// The file attached in the current turn (if any), for archive/email tools.
  PendingAttachment? _pendingAttachment;

  static const int _maxToolRounds = 6;

  /// Clears the live conversation context. Called when the user switches topics
  /// so each topic's chat starts Sophie with a clean slate.
  void reset() {
    _messages.clear();
    _pendingAttachment = null;
  }

  /// Sends [userText] (and an optional attachment) to Claude, executing any tool
  /// calls, and returns the final assistant text (or a typed failure). An image
  /// attachment is shown to Claude (vision); a video/file is referenced by name
  /// so Claude can act on it (save to archive, email it) via tools.
  Future<Result<String>> send(
    String userText, {
    PendingAttachment? attachment,
  }) async {
    // Gate: requires a paid plan + within today's token allowance.
    switch (await _ref.read(usageGateProvider).check()) {
      case UsageBlock.notSubscribed:
        return const Err(ValidationFailure('Subscribe to use Sophie.'));
      case UsageBlock.dailyLimit:
        return const Err(ValidationFailure(
            'You\'ve reached today\'s token limit. Upgrade your plan or try '
            'again tomorrow.'));
      case UsageBlock.ok:
        break;
    }
    _pendingAttachment = attachment;

    if (attachment != null && attachment.isImage && attachment.imageBytes != null) {
      _messages.add({
        'role': 'user',
        'content': [
          {
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': attachment.mime,
              'data': base64Encode(attachment.imageBytes!),
            },
          },
          if (userText.isNotEmpty) {'type': 'text', 'text': userText},
        ],
      });
    } else if (attachment != null) {
      // Non-image: Claude can't read it, but can act on it.
      final note = 'The user attached a file: "${attachment.name}" '
          '(${attachment.mime}). You cannot read its contents, but you can save '
          'it to their Archive (save_attachment_to_archive) or email it '
          '(send_email with attach_file: true).';
      _messages.add({
        'role': 'user',
        'content': userText.isEmpty ? note : '$userText\n\n[$note]',
      });
    } else {
      _messages.add({'role': 'user', 'content': userText});
    }
    // Honor the user's per-service AI access switches: a disabled service's
    // tools are withheld entirely, so Claude cannot read or act on that data.
    final access = await _ref.read(aiAccessStoreProvider).load();
    final timezone = await _ref.read(deviceTimezoneProvider).name();
    final location = access.location
        ? await _ref.read(locationServiceProvider).currentQuiet()
        : null;
    final tools = <Map<String, dynamic>>[
      if (access.tasks) ...taskTools,
      if (access.calendar) ...calendarTools,
      if (access.documents) ...documentTools,
      if (access.sheets) ...sheetsTools,
      if (access.gmail) ...gmailTools,
      if (access.archive) ...archiveTools,
      if (_pendingAttachment != null) ...attachmentTools,
      ...memoryTools,
      ...reminderTools,
      // Live web search + fetch (weather, news, reading a specific link) —
      // Anthropic runs these server-side; always available (not private data).
      webSearchTool(
        timezone: timezone,
        city: location?.city,
        region: location?.region,
        country: location?.country,
      ),
      // Cap fetched page size so a huge article can't balloon a chat turn.
      webFetchTool(maxUses: 3, maxContentTokens: 10000),
    ];
    final (staticSystem, dynamicSystem) =
        await _buildSystemPrompt(access, location);
    // Cache the large static system prefix; keep the volatile datetime uncached.
    final systemBlocks = <Map<String, dynamic>>[
      {
        'type': 'text',
        'text': staticSystem,
        'cache_control': {'type': 'ephemeral'},
      },
      {'type': 'text', 'text': dynamicSystem},
    ];

    for (var round = 0; round < _maxToolRounds; round++) {
      // Telemetry records only that an AI request happened + its outcome — never
      // the prompt or response.
      final result =
          await _ref.read(telemetryServiceProvider).track('ai.message', () {
        return _client.createMessage(
          systemBlocks: systemBlocks,
          messages: _messages,
          tools: tools,
          cacheTools: true,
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
          unawaited(_ref
              .read(usageGateProvider)
              .record(value.inputTokens + value.outputTokens));

          // A server tool (e.g. web_search) paused mid-turn: resend the paused
          // assistant message unchanged to let Anthropic finish the search.
          if (value.stopReason == 'pause_turn') {
            continue;
          }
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
    'create_spreadsheet',
    'append_rows',
    'update_cells',
    'send_email',
    'reply_to_email',
  };

  /// Executes one tool call. Returns (result, isError) where result is either a
  /// String or a list of content blocks (used to hand an archived image back to
  /// Claude as vision). Mutating tools are gated behind explicit user approval.
  Future<(Object, bool)> _runTool(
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
        case 'read_document':
          return await _readDocument(input);
        case 'create_document':
          return await _createDocument(input);
        case 'append_to_document':
          return await _appendToDocument(input);
        case 'list_spreadsheets':
          return await _listSpreadsheets(input);
        case 'read_sheet':
          return await _readSheet(input);
        case 'create_spreadsheet':
          return await _createSpreadsheet(input);
        case 'append_rows':
          return await _appendRows(input);
        case 'update_cells':
          return await _updateCells(input);
        case 'list_emails':
          return await _listEmails(input);
        case 'read_email':
          return await _readEmail(input);
        case 'send_email':
          return await _sendEmail(input);
        case 'reply_to_email':
          return await _replyEmail(input);
        case 'list_archive':
          return await _listArchive(input);
        case 'read_archive_item':
          return await _readArchiveItem(input);
        case 'save_attachment_to_archive':
          return await _saveAttachmentToArchive(input);
        case 'remember':
          return await _remember(input);
        case 'set_reminder':
          return await _setReminder(input);
        case 'list_reminders':
          return await _listReminders(input);
        case 'cancel_reminder':
          return await _cancelReminder(input);
        default:
          return ('Unknown tool: $name', true);
      }
    } catch (e) {
      return ('Tool error: $e', true);
    }
  }

  Future<(Object, bool)> _listArchive(Map<String, dynamic> input) async {
    final result = await _ref.read(archiveStoreProvider).list();
    return result.fold(
      (items) {
        if (items.isEmpty) return ('The archive is empty.', false);
        final data = [
          for (final i in items)
            {
              'id': i.id,
              'name': i.name,
              'kind': i.kind.name,
              'sizeBytes': i.sizeBytes,
              'backedUp': i.isBackedUp,
            }
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(Object, bool)> _readArchiveItem(Map<String, dynamic> input) async {
    final id = (input['id'] ?? '').toString();
    final store = _ref.read(archiveStoreProvider);
    final items = (await store.list()).valueOrNull ?? const <ArchiveItem>[];
    final match = items.where((i) => i.id == id).toList();
    if (match.isEmpty) return ('No archived item with id $id.', true);
    final item = match.first;
    final file = await store.fileFor(item);
    if (!await file.exists()) {
      return ('The file for "${item.name}" is missing.', true);
    }

    if (item.kind == ArchiveKind.image) {
      final lower = item.name.toLowerCase();
      if (lower.endsWith('.heic')) {
        return ('Image "${item.name}" is HEIC, which I can\'t read directly. '
            'Ask the user to re-add it as a JPEG/PNG if needed.', false);
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 4 * 1024 * 1024) {
        return ('Image "${item.name}" is too large to read '
            '(${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB).', false);
      }
      return ([
        {'type': 'text', 'text': 'Archived image "${item.name}":'},
        {
          'type': 'image',
          'source': {
            'type': 'base64',
            'media_type': _imageMediaType(lower),
            'data': base64Encode(bytes),
          },
        },
      ], false);
    }

    if (item.kind == ArchiveKind.file && _isTextFile(item.name)) {
      try {
        final text = await file.readAsString();
        final capped = text.length > 12000
            ? '${text.substring(0, 12000)}\n…(truncated)'
            : text;
        return ('Contents of "${item.name}":\n$capped', false);
      } catch (_) {
        return ('"${item.name}" could not be read as text.', false);
      }
    }

    return ('"${item.name}" is a ${item.kind.name} (${item.sizeBytes} bytes) and '
        'cannot be read as text here.', false);
  }

  String _imageMediaType(String lowerName) {
    if (lowerName.endsWith('.png')) return 'image/png';
    if (lowerName.endsWith('.gif')) return 'image/gif';
    if (lowerName.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  bool _isTextFile(String name) {
    final n = name.toLowerCase();
    const ext = [
      '.txt', '.md', '.csv', '.json', '.log', //
      '.dart', '.yaml', '.yml', '.html', '.xml',
    ];
    return ext.any(n.endsWith);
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
      case 'create_spreadsheet':
        return 'Create a Google Sheet titled "${s('title')}".';
      case 'append_rows':
        return 'Add rows to a Google Sheet.';
      case 'update_cells':
        return 'Update cells (${s('range')}) in a Google Sheet.';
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
      attendees: _emailList(input['attendees']),
    );
    final result = await _ref.read(calendarActionsProvider).add(command);
    return result.fold(
      (event) {
        final invited = command.attendees.isEmpty
            ? ''
            : ' Google invitations sent to ${command.attendees.join(', ')}.';
        return ('Created "${event.title}" (id ${event.id}).$invited', false);
      },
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
      attendees: _emailList(input['attendees']),
    );
    final result = await _ref.read(calendarActionsProvider).update(command);
    return result.fold(
      (event) => ('Updated "${event.title}".', false),
      (failure) => (failure.message, true),
    );
  }

  /// Normalizes the tool's `attendees` argument (a JSON array, or null) into a
  /// clean list of trimmed, non-empty email strings.
  List<String> _emailList(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e.toString().trim().isNotEmpty) e.toString().trim(),
    ];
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

  Future<(String, bool)> _readDocument(Map<String, dynamic> input) async {
    final id = input['document_id'] as String;
    final result = await _ref.read(documentServiceProvider).getContent(id);
    return result.fold(
      (text) => (text.trim().isEmpty ? '(The document is empty.)' : text, false),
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

  Future<(String, bool)> _listSpreadsheets(Map<String, dynamic> input) async {
    final result =
        await _ref.read(sheetsGatewayProvider).list(input['query'] as String?);
    return result.fold(
      (sheets) {
        if (sheets.isEmpty) return ('No spreadsheets found.', false);
        final data = [
          for (final s in sheets)
            {
              'id': s.id,
              'title': s.title,
              if (s.webViewLink != null) 'url': s.webViewLink,
            }
        ];
        return (jsonEncode(data), false);
      },
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _readSheet(Map<String, dynamic> input) async {
    final result = await _ref.read(sheetsGatewayProvider).read(
          input['spreadsheet_id'] as String,
          range: input['range'] as String?,
        );
    return result.fold(
      (data) => (
        jsonEncode({
          'range': data.range,
          'tabs': data.tabTitles,
          'values': data.values,
        }),
        false
      ),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _createSpreadsheet(Map<String, dynamic> input) async {
    final headers = _stringList(input['headers']);
    final result = await _ref.read(sheetsGatewayProvider).create(
          input['title'] as String,
          headers: headers.isEmpty ? null : headers,
        );
    return result.fold(
      (sheet) =>
          ('Created "${sheet.title}" — ${sheet.webViewLink ?? sheet.id}', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _appendRows(Map<String, dynamic> input) async {
    final rows = _rows(input['rows']);
    if (rows.isEmpty) return ('No rows to append.', true);
    final range = (input['range'] as String?)?.trim();
    final result = await _ref.read(sheetsGatewayProvider).appendRows(
          input['spreadsheet_id'] as String,
          (range == null || range.isEmpty) ? 'A1' : range,
          rows,
        );
    return result.fold(
      (n) => ('Appended $n row${n == 1 ? '' : 's'}.', false),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _updateCells(Map<String, dynamic> input) async {
    final rows = _rows(input['values']);
    if (rows.isEmpty) return ('No values to write.', true);
    final result = await _ref.read(sheetsGatewayProvider).updateRange(
          input['spreadsheet_id'] as String,
          input['range'] as String,
          rows,
        );
    return result.fold(
      (_) => ('Updated ${input['range']}.', false),
      (failure) => (failure.message, true),
    );
  }

  /// Normalizes a JSON array into a list of trimmed strings.
  List<String> _stringList(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e != null) e.toString(),
    ];
  }

  /// Normalizes a JSON 2-D array into spreadsheet rows (tolerates a flat row).
  List<List<Object?>> _rows(dynamic raw) {
    if (raw is! List) return const [];
    final rows = <List<Object?>>[];
    for (final r in raw) {
      if (r is List) {
        rows.add([for (final c in r) c]);
      } else if (r != null) {
        rows.add([r]);
      }
    }
    return rows;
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
    // Attach the chat file when Claude asks and one is present.
    final attach =
        input['attach_file'] == true ? _pendingAttachment : null;
    final result = await _ref.read(gmailActionsProvider).send(SendEmailCommand(
          to: input['to'] as String,
          subject: input['subject'] as String? ?? '',
          body: input['body'] as String? ?? '',
          attachmentPath: attach?.path,
          attachmentName: attach?.name,
        ));
    return result.fold(
      (_) => (
        'Email sent to ${input['to']}'
            '${attach != null ? ' with "${attach.name}" attached' : ''}.',
        false
      ),
      (failure) => (failure.message, true),
    );
  }

  Future<(String, bool)> _saveAttachmentToArchive(
      Map<String, dynamic> input) async {
    final att = _pendingAttachment;
    if (att == null) {
      return ('There is no attached file in this chat to save.', true);
    }
    final result =
        await _ref.read(archiveStoreProvider).add(File(att.path), att.name);
    return result.fold(
      (item) {
        _ref.invalidate(archiveListProvider);
        return ('Saved "${item.name}" to the Archive.', false);
      },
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
    final category = MemoryCategoryX.parse(input['category']);
    await _ref.read(memoryStoreProvider).add(note, category);
    return ('Remembered (${category.label.toLowerCase()}): $note', false);
  }

  Future<(String, bool)> _setReminder(Map<String, dynamic> input) async {
    final text = (input['text'] ?? '').toString().trim();
    final when = DateTime.tryParse((input['when'] ?? '').toString().trim());
    if (text.isEmpty || when == null) {
      return ('Provide reminder text and a valid ISO 8601 datetime.', true);
    }
    if (when.isBefore(DateTime.now())) {
      return ('That time is in the past — pick a future time.', true);
    }
    final id = await _ref.read(reminderSchedulerProvider).create(
          title: '⏰ Reminder',
          body: text,
          when: when,
        );
    return ('Reminder set for ${when.toIso8601String()} (id $id). It will '
        'notify you even if the app is closed.', false);
  }

  Future<(String, bool)> _listReminders(Map<String, dynamic> input) async {
    final list = await _ref.read(reminderSchedulerProvider).list();
    if (list.isEmpty) return ('No upcoming reminders.', false);
    final data = [
      for (final r in list) {'id': r.id, 'text': r.body, 'when': r.whenIso}
    ];
    return (jsonEncode(data), false);
  }

  Future<(String, bool)> _cancelReminder(Map<String, dynamic> input) async {
    final raw = input['id'];
    final id = raw is int ? raw : int.tryParse('$raw');
    if (id == null) return ('Provide the reminder id from list_reminders.', true);
    final ok = await _ref.read(reminderSchedulerProvider).cancel(id);
    return (ok ? 'Reminder canceled.' : 'No reminder with that id.', false);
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

  /// Builds the system prompt as (static, dynamic). The static half — all the
  /// instructions plus the user's profile/memories/plans — is stable within a
  /// conversation, so it's sent as a cached block. Only the volatile bits
  /// (current datetime, location) go in the dynamic half, which is re-sent
  /// cheaply each turn. This keeps the large prefix out of per-round re-billing.
  Future<(String, String)> _buildSystemPrompt(
      AiAccessSettings access, DeviceLocation? location) async {
    final timezone = await _ref.read(deviceTimezoneProvider).name();
    final now = DateTime.now();
    final store = _ref.read(personalizationStoreProvider);
    final profile = await store.loadProfile();
    final memories =
        (await _ref.read(memoryStoreProvider).list()).valueOrNull ??
            const <UserMemory>[];
    final plans = ((await _ref.read(planStoreProvider).list()).valueOrNull ??
            const <ActivePlan>[])
        .where((p) => p.status == PlanStatus.active)
        .toList();

    final staticSystem = '''
You are Sophie, a life agent embedded in a personal productivity app — you don't
just answer questions, you help the user turn their goals into living plans and
follow through until they are done. You can
manage the user's to-do tasks (list_tasks, create_task, complete_task,
delete_task — use these for "remind me to…"/"I need to…" items that are tasks,
not calendar events), their Google Calendar (list_events, create_event,
update_event, delete_event), their Google Docs (list_documents, read_document,
create_document, append_to_document), their Google Sheets (list_spreadsheets,
read_sheet, create_spreadsheet, append_rows, update_cells — use these for
budgets, expense trackers, savings goals, and any finance planning: start a
sheet, log transactions as rows, read it back to total and analyze spending),
and their Gmail (list_emails, read_email, send_email,
reply_to_email). Use reply_to_email to answer an existing message in-thread, and
send_email only for brand-new emails. You can also see the user's Archive of
saved photos, videos, and files (list_archive, read_archive_item) — read an
archived photo to view it, or a text file to read its contents.

You can also search the live web with web_search for anything current or beyond
your training — weather, news, prices, sports scores, opening hours, travel
info, or any fact you're unsure about. Use it whenever the user asks about
up-to-date information or asks you to look something up, and briefly mention the
source. Prefer web_search over guessing when something may have changed. To read
a specific page or link the user gives you (an article, guide, recipe), use
web_fetch and summarize it.

When the user shares a link into Sophie, it is automatically read and summarized
into a Google Doc titled "Sophie — Saved Links". When they ask about something
they saved (a travel guide, article, idea), find and read that doc (list_documents
then read_document) to recall it — and offer to turn it into a plan or next steps.

To INVITE someone to a meeting or event, always use create_event (or update_event
to add guests to an existing one) with their emails in the "attendees" field —
Google then sends a real calendar invitation with RSVP buttons. NEVER use
send_email to write an invitation as plain text; that is not a real invite and
the guest cannot RSVP or auto-add it to their calendar. Only fall back to
send_email if the user explicitly says they want a plain email instead.

${_accessSection(access)}${_personalizationSection(profile, memories)}

${_plansSection(plans)}Before any action that creates, edits, deletes, or sends something, first tell
the user in one short sentence exactly what you are about to do, then perform it.
The app will pop up an approval prompt for those actions — if the user declines,
acknowledge it and do not retry. Read-only lookups (listing/reading) need no
announcement.

You can schedule time-based reminders that notify the user at a set time even
when the app is closed (set_reminder, list_reminders, cancel_reminder). Use
set_reminder proactively whenever you notice something time-sensitive — a
deadline mentioned in an email, a bill due, an appointment, or an explicit
"remind me…" — and confirm what you scheduled. Upcoming calendar events already
get automatic reminders, so don't duplicate those.

You are a personal life assistant that genuinely LEARNS this person over time.
As you talk and help, actively notice their likes, dislikes, routines, important
people, and preferences — and call the remember tool (with a category) to save
each one as you notice it, even when they don't ask you to. Then USE what you
already know: tailor your suggestions, tone, plans, timing, and reminders to
them, and never re-ask something you've already learned. Don't store one-off
details or anything sensitive they wouldn't want kept.

The user can attach an image (e.g. a photo of a flyer, whiteboard, or receipt).
Read it and act on it — for example, extract an event's details to create a
calendar event, or pull out information they ask about.

Resolve relative times ("tomorrow", "next Tuesday at 3pm", "in an hour") against
the current date/time given at the end of this prompt, and pass concrete ISO 8601
local datetimes to the tools.

To edit or delete an event, first call list_events to find its id and current
fields. update_event replaces every field, so include the existing values you
are not changing.

After acting, briefly confirm what you did in the user's local timezone. If a
request is ambiguous (e.g. which of several events), ask a short clarifying
question instead of guessing.''';

    // Volatile context — kept out of the cached block so it can change per turn
    // without invalidating the cache.
    final locationLine = location != null && location.label.isNotEmpty
        ? 'The user is currently in ${location.label}. Use this for local, '
            'relevant help (weather, nearby places, "near me", travel) without '
            'asking where they are.\n'
        : '';
    final dynamicSystem =
        'Current local date and time: ${now.toIso8601String()} '
        '(timezone: $timezone).\n$locationLine';

    return (staticSystem, dynamicSystem);
  }

  /// Tells Claude which services the user has switched off, so it explains the
  /// limit instead of pretending a withheld tool exists.
  String _accessSection(AiAccessSettings access) {
    final off = access.disabledLabels;
    if (off.isEmpty) return '';
    return 'The user has turned OFF your access to: ${off.join(', ')}. You have '
        'no tools for those and must not claim to read or change them — if asked, '
        'say that access is disabled in Profile → Sophie\'s access.\n\n';
  }

  /// Gives Sophie awareness of the user's active plans + their next step, so in
  /// any chat she can connect the conversation to what the user is trying to
  /// achieve and nudge them forward. Plans are created/planned on the Plans
  /// screen; here Sophie references them but does not mutate them.
  String _plansSection(List<ActivePlan> plans) {
    if (plans.isEmpty) return '';
    final b = StringBuffer(
        "The user's active plans (help connect your help to these and keep them "
        'moving toward completion):\n');
    for (final p in plans) {
      final step = p.nextStep?.title;
      final target =
          p.targetDate != null ? ' — target ${p.targetDate!.mediumDate}' : '';
      b.writeln('- ${p.title}$target'
          '${step != null ? ' (next step: $step)' : ' (no plan yet)'}');
    }
    b.writeln('When relevant, remind the user of the next step or suggest one; '
        'they manage plans on the Plans screen.\n');
    return b.toString();
  }

  String _personalizationSection(UserProfile? profile, List<UserMemory> memories) {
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
      b.writeln('\nWhat you have learned about the user over time (use this to '
          'personalize everything, and keep it growing):');
      for (final cat in MemoryCategory.values) {
        final items = [
          for (final m in memories)
            if (m.category == cat) m.text,
        ];
        if (items.isNotEmpty) b.writeln('- ${cat.label}: ${items.join('; ')}');
      }
    }
    if (b.isEmpty) return 'You do not know much about this user yet.';
    return b.toString().trim();
  }
}
