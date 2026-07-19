/// Purpose: Riverpod wiring for what Sophie has learned — the memory list plus
/// actions to add/delete, keeping the list fresh.
/// Responsibilities: expose memoriesProvider + MemoryActions.
/// Dependencies: flutter_riverpod, memory store.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/result.dart';
import '../data/memory_store.dart';
import '../domain/user_memory.dart';

/// Everything Sophie has learned about the signed-in user, newest first.
final memoriesProvider = FutureProvider.autoDispose<List<UserMemory>>((ref) async {
  final result = await ref.watch(memoryStoreProvider).list();
  return result.fold((items) => items, (_) => const <UserMemory>[]);
});

final memoryActionsProvider = Provider<MemoryActions>((ref) => MemoryActions(ref));

class MemoryActions {
  MemoryActions(this._ref);
  final Ref _ref;

  Future<void> add(String text, MemoryCategory category) async {
    final result = await _ref.read(memoryStoreProvider).add(text, category);
    if (result.isSuccess) _ref.invalidate(memoriesProvider);
  }

  Future<Result<void>> delete(String id) async {
    final result = await _ref.read(memoryStoreProvider).delete(id);
    if (result.isSuccess) _ref.invalidate(memoriesProvider);
    return result;
  }
}
