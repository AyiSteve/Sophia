/// Purpose: The "Act" step. Turns a LifeItem's suggested action into a real
/// object using Sophie's existing services — a Google Task, a Calendar event, a
/// reminder (task with a due date), or a Google Doc — and records the backlink
/// on the item. The integrations are unchanged; this is the single adapter that
/// drives them from LifeItems.
/// Responsibilities: materialize one suggested action; mark it accepted +
/// store the created ref id back on the item.
/// Dependencies: flutter_riverpod, task/calendar/document actions, repository.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';
import '../../calendar/domain/commands/calendar_commands.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../documents/domain/commands/document_commands.dart';
import '../../documents/presentation/document_providers.dart';
import '../../tasks/domain/commands/task_commands.dart';
import '../../tasks/presentation/task_providers.dart';
import '../domain/life_item.dart';
import 'life_item_repository.dart';

final actionMaterializerProvider =
    Provider<ActionMaterializer>((ref) => ActionMaterializer(ref));

class ActionMaterializer {
  ActionMaterializer(this._ref);
  final Ref _ref;

  /// Materializes the suggested action at [index] on [item]. Returns the updated
  /// item (action marked accepted) or a failure.
  Future<Result<LifeItem>> materialize(LifeItem item, int index) async {
    if (index < 0 || index >= item.suggestedActions.length) {
      return const Err(ValidationFailure('No such action.'));
    }
    final action = item.suggestedActions[index];
    final type = (action['type'] ?? '').toString();
    final payload = (action['payload'] is Map)
        ? (action['payload'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final label = (action['label'] ?? '').toString();
    final title =
        (payload['title'] ?? '').toString().trim().isNotEmpty == true
            ? payload['title'].toString().trim()
            : label;
    final dueInDays = (payload['dueInDays'] as num?)?.toInt();
    final backlink = 'From Sophie item: ${item.title} [${item.id}]';

    Result<String> created; // returns a ref id / description on success
    switch (type) {
      case 'task':
      case 'reminder':
        final r = await _ref.read(taskActionsProvider).create(CreateTaskCommand(
              title: title,
              notes: backlink,
              dueAt: dueInDays == null
                  ? null
                  : DateTime.now().add(Duration(days: dueInDays)),
            ));
        created = r.fold((t) => Success(t.id), (f) => Err(f));
      case 'event':
        final day = DateTime.now().add(Duration(days: dueInDays ?? 0));
        final start = DateTime(day.year, day.month, day.day);
        final durationMin = (payload['durationMin'] as num?)?.toInt();
        final r = await _ref.read(calendarActionsProvider).add(CreateEventCommand(
              title: title,
              start: durationMin != null
                  ? start.add(const Duration(hours: 9))
                  : start,
              end: durationMin != null
                  ? start.add(Duration(hours: 9, minutes: durationMin))
                  : start.add(const Duration(days: 1)),
              allDay: durationMin == null,
              description: backlink,
              attendees: const [],
            ));
        created = r.fold((e) => Success(e.id), (f) => Err(f));
      case 'doc':
        final r =
            await _ref.read(documentActionsProvider).create(CreateDocumentCommand(
                  title: title,
                  content: '${payload['content'] ?? item.summary ?? ''}\n\n$backlink',
                ));
        created = r.fold((d) => Success(d.openUrl), (f) => Err(f));
      default:
        return const Err(ValidationFailure('Unsupported action.'));
    }

    final refId = created.valueOrNull;
    if (refId == null) return Err(created.failureOrNull!);

    // Mark the action accepted with the created ref.
    final actions = [
      for (var i = 0; i < item.suggestedActions.length; i++)
        if (i == index)
          {...item.suggestedActions[i], 'status': 'accepted', 'createdRefId': refId}
        else
          item.suggestedActions[i],
    ];
    final updated =
        item.copyWith(suggestedActions: actions, updatedAt: DateTime.now());
    return _ref.read(lifeItemRepositoryProvider).save(updated);
  }

  /// Dismiss a suggested action without acting on it.
  Future<Result<LifeItem>> dismiss(LifeItem item, int index) async {
    if (index < 0 || index >= item.suggestedActions.length) {
      return Success(item);
    }
    final actions = [
      for (var i = 0; i < item.suggestedActions.length; i++)
        if (i == index)
          {...item.suggestedActions[i], 'status': 'dismissed'}
        else
          item.suggestedActions[i],
    ];
    return _ref.read(lifeItemRepositoryProvider).save(
        item.copyWith(suggestedActions: actions, updatedAt: DateTime.now()));
  }
}
