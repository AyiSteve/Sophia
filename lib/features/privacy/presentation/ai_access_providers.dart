/// Purpose: Riverpod wiring for the AI access switches.
/// Responsibilities: expose the store, the current settings, and a controller
/// the Profile screen uses to flip each service on/off.
/// Dependencies: flutter_riverpod, google_providers (firebaseAuth), auth state.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/ai_access_store.dart';
import '../domain/ai_access_settings.dart';

final aiAccessStoreProvider = Provider<AiAccessStore>(
  (ref) => AiAccessStore(ref.watch(firebaseAuthProvider)),
);

/// The signed-in user's AI access settings. Re-reads on sign-in/out.
final aiAccessProvider =
    AsyncNotifierProvider<AiAccessController, AiAccessSettings>(
        AiAccessController.new);

class AiAccessController extends AsyncNotifier<AiAccessSettings> {
  @override
  Future<AiAccessSettings> build() {
    ref.watch(authStateProvider); // refresh when the account changes
    return ref.watch(aiAccessStoreProvider).load();
  }

  /// Flip one service on/off and persist. Optimistically updates state.
  Future<void> setService(AiService service, bool enabled) async {
    final current = state.valueOrNull ?? const AiAccessSettings();
    final updated = switch (service) {
      AiService.calendar => current.copyWith(calendar: enabled),
      AiService.gmail => current.copyWith(gmail: enabled),
      AiService.tasks => current.copyWith(tasks: enabled),
      AiService.documents => current.copyWith(documents: enabled),
      AiService.sheets => current.copyWith(sheets: enabled),
      AiService.archive => current.copyWith(archive: enabled),
      AiService.location => current.copyWith(location: enabled),
    };
    state = AsyncData(updated);
    await ref.read(aiAccessStoreProvider).save(updated);
  }
}

enum AiService { calendar, gmail, tasks, documents, sheets, archive, location }
