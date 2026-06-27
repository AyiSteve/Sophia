/// Purpose: Holds the assistant conversation shown in the chat UI and drives
/// the AI orchestrator. This is where natural language becomes calendar actions.
/// Responsibilities: Append user/assistant messages; toggle the sending state;
/// delegate the actual work to the AssistantOrchestrator.
/// Dependencies: flutter_riverpod, chat entity, assistant orchestrator.
library;

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../ai/data/assistant_orchestrator.dart';
import '../../calendar/domain/entities/calendar_event.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../personalization/presentation/personalization_providers.dart';
import '../domain/entities/chat_message.dart';

final chatControllerProvider =
    NotifierProvider<ChatController, List<ChatMessage>>(ChatController.new);

class ChatController extends Notifier<List<ChatMessage>> {
  int _seq = 0;

  @override
  List<ChatMessage> build() {
    _loadGreeting(); // proactive reminder, loaded asynchronously
    return const [];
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
  Future<void> send(String text,
      {Uint8List? image, String? imageMediaType}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && image == null) return;

    state = [...state, _message(trimmed, ChatAuthor.user, image: image)];
    ref.read(assistantSendingProvider.notifier).state = true;

    final result = await ref.read(assistantOrchestratorProvider).send(
          trimmed,
          imageBytes: image,
          imageMediaType: imageMediaType,
        );

    ref.read(assistantSendingProvider.notifier).state = false;
    final reply = result.fold((text) => text, (failure) => failure.message);
    state = [...state, _message(reply, ChatAuthor.sophie)];
  }

  /// Injects a message from Sophie not triggered by the user (e.g. a proactive
  /// email alert from the background monitor).
  void injectAssistant(String text) {
    state = [...state, _message(text, ChatAuthor.sophie)];
  }

  ChatMessage _message(String text, ChatAuthor author, {Uint8List? image}) {
    _seq += 1;
    return ChatMessage(
      id: 'm${_seq}_${author.name}',
      text: text,
      author: author,
      timestamp: DateTime.fromMillisecondsSinceEpoch(_seq),
      image: image,
    );
  }
}
