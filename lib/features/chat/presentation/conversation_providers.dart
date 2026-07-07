/// Purpose: Riverpod wiring for chat conversations (topics): the list of
/// topics, the currently-selected topic, and create/rename/delete actions.
/// Responsibilities: ensure a default "General" topic exists; manage the list.
/// Dependencies: flutter_riverpod, conversation store, auth state.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/conversation_store.dart';
import '../domain/conversation.dart';

/// The currently open chat (null → the default "General" chat).
final currentConversationIdProvider = StateProvider<String?>((ref) => null);

/// The currently selected topic (category) on the Home screen.
final currentTopicProvider = StateProvider<String>((ref) => kDefaultTopic);

/// Distinct topic names, most-recently-active first.
final topicsProvider = Provider<List<String>>((ref) {
  final convos = ref.watch(conversationsProvider).valueOrNull ?? const [];
  final seen = <String>[];
  for (final c in convos) {
    if (!seen.contains(c.topic)) seen.add(c.topic);
  }
  if (!seen.contains(kDefaultTopic)) seen.insert(0, kDefaultTopic);
  return seen;
});

final conversationsProvider =
    AsyncNotifierProvider<ConversationsController, List<Conversation>>(
        ConversationsController.new);

class ConversationsController extends AsyncNotifier<List<Conversation>> {
  @override
  Future<List<Conversation>> build() async {
    ref.watch(authStateProvider); // reload when the account changes
    final store = ref.read(conversationStoreProvider);
    var list = await store.listConversations();
    // Guarantee the default "General" chat always exists.
    if (!list.any((c) => c.id == kDefaultConversationId)) {
      final now = DateTime.now();
      list = [
        Conversation(
            id: kDefaultConversationId,
            title: 'Chat',
            topic: kDefaultTopic,
            createdAt: now,
            updatedAt: now),
        ...list,
      ];
      await store.saveConversations(list);
    }
    return list;
  }

  /// All chats filed under [topic], most-recently-active first.
  List<Conversation> chatsInTopic(String topic) =>
      (state.valueOrNull ?? const <Conversation>[])
          .where((c) => c.topic == topic)
          .toList();

  /// Creates a new chat under [topic] and returns it.
  Future<Conversation> create({required String topic, String? title}) async {
    final store = ref.read(conversationStoreProvider);
    final now = DateTime.now();
    final count = chatsInTopic(topic).length;
    final conv = Conversation(
      id: 'c${now.microsecondsSinceEpoch}',
      title: (title == null || title.trim().isEmpty)
          ? 'Chat ${count + 1}'
          : title.trim(),
      topic: topic.trim().isEmpty ? kDefaultTopic : topic.trim(),
      createdAt: now,
      updatedAt: now,
    );
    final list = [conv, ...(state.valueOrNull ?? const <Conversation>[])];
    state = AsyncData(list);
    await store.saveConversations(list);
    return conv;
  }

  /// Bumps a topic's updatedAt (called when a message is sent) so the list
  /// stays ordered by recency.
  Future<void> touch(String convId) async {
    final current = state.valueOrNull;
    if (current == null) return;
    final list = [
      for (final c in current)
        c.id == convId ? c.copyWith(updatedAt: DateTime.now()) : c
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    state = AsyncData(list);
    await ref.read(conversationStoreProvider).saveConversations(list);
  }

  Future<void> rename(String convId, String title) async {
    final current = state.valueOrNull;
    if (current == null || title.trim().isEmpty) return;
    final list = [
      for (final c in current)
        c.id == convId ? c.copyWith(title: title.trim()) : c
    ];
    state = AsyncData(list);
    await ref.read(conversationStoreProvider).saveConversations(list);
  }

  /// Deletes a topic (the default "General" cannot be deleted).
  Future<void> delete(String convId) async {
    if (convId == kDefaultConversationId) return;
    final store = ref.read(conversationStoreProvider);
    await store.deleteConversation(convId);
    final list = (state.valueOrNull ?? const <Conversation>[])
        .where((c) => c.id != convId)
        .toList();
    state = AsyncData(list);
    await store.saveConversations(list);
  }
}
