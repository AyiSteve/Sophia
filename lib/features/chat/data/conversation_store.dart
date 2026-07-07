/// Purpose: On-device storage for chat conversations (topics): the conversation
/// index plus each conversation's message history, per user.
/// Responsibilities: list/save conversations; load/save per-conversation
/// messages; delete. Migrates the old single-history file into the default
/// "General" conversation.
/// Dependencies: path_provider, firebase_auth (uid namespace), dart:io.
library;

import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/providers/google_providers.dart';
import '../domain/conversation.dart';
import '../domain/entities/chat_message.dart';

final conversationStoreProvider = Provider<ConversationStore>(
  (ref) => ConversationStore(ref.watch(firebaseAuthProvider)),
);

class ConversationStore {
  ConversationStore(this._auth);

  final FirebaseAuth _auth;

  /// Keep the most recent N messages per conversation.
  static const int _cap = 200;

  String get _uid => _auth.currentUser?.uid ?? 'anon';

  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/chat');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _indexFile() async =>
      File('${(await _dir()).path}/conversations_$_uid.json');
  Future<File> _msgFile(String convId) async =>
      File('${(await _dir()).path}/history_${_uid}_$convId.json');
  Future<File> _legacyFile() async =>
      File('${(await _dir()).path}/history_$_uid.json');

  Future<List<Conversation>> listConversations() async {
    try {
      final file = await _indexFile();
      if (!await file.exists()) return const [];
      return (jsonDecode(await file.readAsString()) as List)
          .map((e) => Conversation.fromJson((e as Map).cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveConversations(List<Conversation> conversations) async {
    try {
      final file = await _indexFile();
      await file.writeAsString(
          jsonEncode([for (final c in conversations) c.toJson()]));
    } catch (_) {}
  }

  Future<List<ChatMessage>> loadMessages(String convId) async {
    try {
      var file = await _msgFile(convId);
      if (!await file.exists()) {
        // Migrate the pre-topics single history into "General".
        if (convId == kDefaultConversationId) {
          final legacy = await _legacyFile();
          if (await legacy.exists()) {
            file = legacy;
          } else {
            return const [];
          }
        } else {
          return const [];
        }
      }
      return (jsonDecode(await file.readAsString()) as List)
          .map((e) => ChatMessage.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveMessages(String convId, List<ChatMessage> messages) async {
    try {
      final capped = messages.length > _cap
          ? messages.sublist(messages.length - _cap)
          : messages;
      final file = await _msgFile(convId);
      await file.writeAsString(
          jsonEncode([for (final m in capped) m.toJson()]));
    } catch (_) {}
  }

  Future<void> deleteConversation(String convId) async {
    try {
      final file = await _msgFile(convId);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
