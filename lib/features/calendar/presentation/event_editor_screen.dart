/// Purpose: Custom full-screen editor for creating and editing a calendar event.
/// Mirrors Google Calendar's core fields (title, all-day, start/end, repeat,
/// location, guests, notification, description) in a clean, simple layout.
/// Responsibilities: Collect input, build a Create/Update command, submit it via
/// [calendarActionsProvider]. No API logic here.
/// Dependencies: flutter, flutter_riverpod, calendar providers/commands/values.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../domain/commands/calendar_commands.dart';
import '../domain/entities/calendar_event.dart';
import '../domain/value/event_recurrence.dart';
import '../domain/value/event_reminder.dart';
import 'calendar_providers.dart';
import 'widgets/editor_row.dart';

/// Opens the editor. Pass [existing] to edit, or null to create on [initialDay].
Future<void> openEventEditor(
  BuildContext context, {
  CalendarEvent? existing,
  required DateTime initialDay,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EventEditorScreen(existing: existing, initialDay: initialDay),
    ),
  );
}

class EventEditorScreen extends ConsumerStatefulWidget {
  const EventEditorScreen({super.key, this.existing, required this.initialDay});

  final CalendarEvent? existing;
  final DateTime initialDay;

  bool get isEditing => existing != null;

  @override
  ConsumerState<EventEditorScreen> createState() => _EventEditorScreenState();
}

class _EventEditorScreenState extends ConsumerState<EventEditorScreen> {
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _guestController = TextEditingController();

  late DateTime _start;
  late DateTime _end;
  bool _allDay = false;
  EventRecurrence _recurrence = EventRecurrence.none;
  EventReminderOption _reminder = EventReminderOption.min30;
  final List<String> _guests = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _titleController.text = existing.title;
      _locationController.text = existing.location ?? '';
      _descriptionController.text = existing.description ?? '';
      _start = existing.start;
      _end = existing.end;
      _allDay = existing.allDay;
      _recurrence = EventRecurrence.fromRule(existing.recurrenceRule);
      _reminder = EventReminderOption.fromMinutes(existing.reminderMinutes);
      _guests.addAll(existing.attendees);
    } else {
      final base = DateTime(widget.initialDay.year, widget.initialDay.month,
          widget.initialDay.day, TimeOfDay.now().hour + 1);
      _start = base;
      _end = base.add(const Duration(hours: 1));
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    _guestController.dispose();
    super.dispose();
  }

  // --- date / time editing ---------------------------------------------------

  Future<void> _editDate({required bool isStart}) async {
    final current = isStart ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => _applyDate(isStart: isStart, date: picked));
  }

  Future<void> _editTime({required bool isStart}) async {
    final current = isStart ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null) return;
    setState(() => _applyTime(isStart: isStart, time: picked));
  }

  void _applyDate({required bool isStart, required DateTime date}) {
    final old = isStart ? _start : _end;
    final updated = DateTime(date.year, date.month, date.day, old.hour, old.minute);
    _assign(isStart: isStart, value: updated);
  }

  void _applyTime({required bool isStart, required TimeOfDay time}) {
    final old = isStart ? _start : _end;
    final updated =
        DateTime(old.year, old.month, old.day, time.hour, time.minute);
    _assign(isStart: isStart, value: updated);
  }

  /// Keeps end ≥ start: moving start forward drags end with it.
  void _assign({required bool isStart, required DateTime value}) {
    if (isStart) {
      final delta = _end.difference(_start);
      _start = value;
      if (_end.isBefore(_start)) _end = _start.add(delta.isNegative ? const Duration(hours: 1) : delta);
    } else {
      _end = value.isBefore(_start) ? _start.add(const Duration(hours: 1)) : value;
    }
  }

  // --- guests ----------------------------------------------------------------

  void _addGuest() {
    final email = _guestController.text.trim();
    if (email.isEmpty) return;
    if (!email.contains('@')) {
      _snack('Enter a valid email.');
      return;
    }
    setState(() {
      if (!_guests.contains(email)) _guests.add(email);
      _guestController.clear();
    });
  }

  // --- option pickers --------------------------------------------------------

  Future<void> _pickRecurrence() async {
    final choice = await _pickFromSheet<EventRecurrence>(
      title: 'Repeat',
      options: EventRecurrence.values,
      labelOf: (v) => v.label,
      selected: _recurrence,
    );
    if (choice != null) setState(() => _recurrence = choice);
  }

  Future<void> _pickReminder() async {
    final choice = await _pickFromSheet<EventReminderOption>(
      title: 'Notification',
      options: EventReminderOption.values,
      labelOf: (v) => v.label,
      selected: _reminder,
    );
    if (choice != null) setState(() => _reminder = choice);
  }

  Future<T?> _pickFromSheet<T>({
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required T selected,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final option in options)
              ListTile(
                title: Text(labelOf(option)),
                trailing: option == selected
                    ? const Icon(Icons.check, color: Colors.deepPurple)
                    : null,
                onTap: () => Navigator.of(context).pop(option),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // --- save / delete ---------------------------------------------------------

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) {
      _snack('Please add a title.');
      return;
    }
    setState(() => _saving = true);

    final title = _titleController.text.trim();
    final location =
        _locationController.text.trim().isEmpty ? null : _locationController.text.trim();
    final description = _descriptionController.text.trim().isEmpty
        ? null
        : _descriptionController.text.trim();

    final actions = ref.read(calendarActionsProvider);
    final result = widget.isEditing
        ? await actions.update(UpdateEventCommand(
            eventId: widget.existing!.id,
            title: title,
            start: _start,
            end: _end,
            allDay: _allDay,
            location: location,
            description: description,
            attendees: List.of(_guests),
            reminderMinutes: _reminder.minutes,
            recurrenceRule: _recurrence.rule,
          ))
        : await actions.add(CreateEventCommand(
            title: title,
            start: _start,
            end: _end,
            allDay: _allDay,
            location: location,
            description: description,
            attendees: List.of(_guests),
            reminderMinutes: _reminder.minutes,
            recurrenceRule: _recurrence.rule,
          ));

    if (!mounted) return;
    result.fold(
      (_) => Navigator.of(context).pop(),
      (failure) {
        setState(() => _saving = false);
        _snack(failure.message);
      },
    );
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete event?'),
        content: const Text('This removes it from Google Calendar.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;

    final result =
        await ref.read(calendarActionsProvider).delete(widget.existing!.id);
    if (!mounted) return;
    result.fold(
      (_) => Navigator.of(context).pop(),
      (failure) => _snack(failure.message),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit event' : 'New event'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _titleField(),
          const Divider(height: 1),
          _allDayRow(),
          _startEndRows(),
          const Divider(height: 1),
          _recurrenceRow(),
          const Divider(height: 1),
          _locationRow(),
          _guestsRow(),
          _reminderRow(),
          const Divider(height: 1),
          _descriptionRow(),
          if (widget.isEditing) _deleteButton(),
        ],
      ),
    );
  }

  Widget _titleField() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: TextField(
          controller: _titleController,
          autofocus: !widget.isEditing,
          textCapitalization: TextCapitalization.sentences,
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: const InputDecoration(
            hintText: 'Add title',
            border: InputBorder.none,
          ),
        ),
      );

  Widget _allDayRow() => SwitchListTile(
        secondary: const Icon(Icons.schedule),
        title: const Text('All-day'),
        value: _allDay,
        onChanged: (v) => setState(() => _allDay = v),
      );

  Widget _startEndRows() => Padding(
        padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
        child: Column(
          children: [
            _dateTimeRow(label: 'Starts', dateTime: _start, isStart: true),
            const SizedBox(height: 4),
            _dateTimeRow(label: 'Ends', dateTime: _end, isStart: false),
          ],
        ),
      );

  Widget _dateTimeRow({
    required String label,
    required DateTime dateTime,
    required bool isStart,
  }) {
    return Row(
      children: [
        const SizedBox(width: 40),
        Expanded(child: Text(label)),
        ActionChip(
          label: Text(dateTime.mediumDate),
          onPressed: () => _editDate(isStart: isStart),
        ),
        if (!_allDay) ...[
          const SizedBox(width: 8),
          ActionChip(
            label: Text(dateTime.hm),
            onPressed: () => _editTime(isStart: isStart),
          ),
        ],
      ],
    );
  }

  Widget _recurrenceRow() => EditorRow(
        icon: Icons.repeat,
        onTap: _pickRecurrence,
        child: Text(_recurrence.label),
      );

  Widget _locationRow() => EditorRow(
        icon: Icons.location_on_outlined,
        child: TextField(
          controller: _locationController,
          decoration: const InputDecoration(
            hintText: 'Add location',
            border: InputBorder.none,
            isDense: true,
          ),
        ),
      );

  Widget _guestsRow() => EditorRow(
        icon: Icons.people_outline,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _guestController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                hintText: 'Add guests (email)',
                border: InputBorder.none,
                isDense: true,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: _addGuest,
                ),
              ),
              onSubmitted: (_) => _addGuest(),
            ),
            if (_guests.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [
                  for (final email in _guests)
                    Chip(
                      label: Text(email),
                      onDeleted: () => setState(() => _guests.remove(email)),
                    ),
                ],
              ),
          ],
        ),
      );

  Widget _reminderRow() => EditorRow(
        icon: Icons.notifications_outlined,
        onTap: _pickReminder,
        child: Text(_reminder.label),
      );

  Widget _descriptionRow() => EditorRow(
        icon: Icons.notes,
        child: TextField(
          controller: _descriptionController,
          maxLines: null,
          decoration: const InputDecoration(
            hintText: 'Add description',
            border: InputBorder.none,
            isDense: true,
          ),
        ),
      );

  Widget _deleteButton() => Padding(
        padding: const EdgeInsets.all(16),
        child: OutlinedButton.icon(
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete event'),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
        ),
      );
}
