/// Purpose: Holds the assistant conversation shown in the chat UI and drives
/// the AI orchestrator. This is where natural language becomes calendar actions.
/// Responsibilities: Append user/assistant messages; toggle the sending state;
/// delegate the actual work to the AssistantOrchestrator.
/// Dependencies: flutter_riverpod, chat entity, assistant orchestrator.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../../ai/domain/pending_attachment.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../calendar/domain/entities/calendar_event.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../personalization/presentation/personalization_providers.dart';
import '../domain/conversation.dart';
import '../domain/entities/chat_message.dart';
import 'conversation_providers.dart';
import '../data/conversation_store.dart';

final chatControllerProvider =
    NotifierProvider<ChatController, List<ChatMessage>>(ChatController.new);

class ChatController extends Notifier<List<ChatMessage>> {
  int _seq = 0;

  @override
  List<ChatMessage> build() {
    // Re-run when the user changes (login) OR the selected topic changes, so we
    // load the right thread's history once the uid/topic is known.
    final uid = ref.watch(authStateProvider.select((a) => a.valueOrNull?.uid));
    final convId =
        ref.watch(currentConversationIdProvider) ?? kDefaultConversationId;
    if (uid != null) _restore(convId);
    return const [];
  }

  /// Restores the [convId] topic's saved messages. If there are none, shows the
  /// greeting. Also resets Sophie's live context for the topic switch.
  Future<void> _restore(String convId) async {
    final saved = await ref.read(conversationStoreProvider).loadMessages(convId);
    // Switching topics starts Sophie's context fresh for this thread.
    ref.read(assistantOrchestratorProvider).reset();
    // Guard against a stale async finishing after another switch.
    final currentConv =
        ref.read(currentConversationIdProvider) ?? kDefaultConversationId;
    if (currentConv != convId || state.isNotEmpty) return;
    if (saved.isNotEmpty) {
      _seq = saved.length; // keep new message ids unique
      state = saved;
    } else {
      await _loadGreeting();
    }
  }

  /// Persists the current topic's conversation (best-effort, fire-and-forget).
  void _persist() {
    final convId =
        ref.read(currentConversationIdProvider) ?? kDefaultConversationId;
    unawaited(ref.read(conversationStoreProvider).saveMessages(convId, state));
    unawaited(ref.read(conversationsProvider.notifier).touch(convId));
  }

  /// Opens the chat with a personalized reminder: a time-of-day greeting by name
  /// plus today's agenda. Deterministic (no Claude call) so it's instant + free.
  Future<void> _loadGreeting() async {
    final profile = await ref.read(personalizationStoreProvider).loadProfile();
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final result = await ref
        .read(calendarServiceProvider)
        .eventsInRange(startOfDay, endOfDay);
    final events = result.valueOrNull ?? const <CalendarEvent>[];

    // Don't clobber anything the user already sent while we were loading.
    if (state.isNotEmpty) return;
    state = [_message(_composeGreeting(profile?.name ?? '', events), ChatAuthor.sophie)];
  }

  String _composeGreeting(String name, List<CalendarEvent> events) {
    final hour = DateTime.now().hour;
    final part = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';
    final hi = name.isEmpty ? '$part!' : '$part, $name!';

    if (events.isEmpty) {
      return '$hi Nothing on your calendar today — what can I help you with?';
    }
    final shown = events.take(3).map((e) {
      return e.allDay ? '"${e.title}" (all day)' : '"${e.title}" at ${e.start.hm}';
    }).join(', ');
    final more = events.length > 3 ? ', and ${events.length - 3} more' : '';
    final count = events.length == 1 ? '1 thing' : '${events.length} things';
    return '$hi You have $count on your calendar today: $shown$more. '
        'Want a hand with anything?';
  }

  /// Send the user's message (and optional image) to Claude and append the reply.
  Future<void> send(String text, {PendingAttachment? attachment}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachment == null) return;

    state = [
      ...state,
      _message(
        trimmed,
        ChatAuthor.user,
        image: attachment?.isImage == true ? attachment!.imageBytes : null,
        attachmentLabel:
            (attachment != null && !attachment.isImage) ? attachment.name : null,
      ),
    ];
    ref.read(assistantSendingProvider.notifier).state = true;

    final result = await ref
        .read(assistantOrchestratorProvider)
        .send(trimmed, attachment: attachment);

    ref.read(assistantSendingProvider.notifier).state = false;
    final reply = result.fold((text) => text, (failure) => failure.message);
    state = [...state, _message(reply, ChatAuthor.sophie)];
    _persist();
  }

  /// Injects a message from Sophie not triggered by the user (e.g. a proactive
  /// email alert from the background monitor).
  void injectAssistant(String text) {
    state = [...state, _message(text, ChatAuthor.sophie)];
    _persist();
  }

  ChatMessage _message(String text, ChatAuthor author,
      {Uint8List? image, String? attachmentLabel}) {
    _seq += 1;
    return ChatMessage(
      id: 'm${_seq}_${author.name}',
      text: text,
      author: author,
      timestamp: DateTime.now(), // real send time (shown in the chat)
      image: image,
      attachmentLabel: attachmentLabel,
    );
  }
}
