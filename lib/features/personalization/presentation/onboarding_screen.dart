/// Purpose: Onboarding "application" — the user tells Sophie who they are and
/// what they want help with. Reused for editing the profile later.
/// Responsibilities: Collect the profile, save it, refresh the profile provider.
/// Dependencies: flutter, flutter_riverpod, personalization providers + model.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/user_profile.dart';
import 'personalization_providers.dart';

const List<String> kTones = [
  'Warm & friendly',
  'Concise & direct',
  'Professional',
];

/// Guided options so users don't face a blank box. Tap what you want Sophie to
/// help with — these become concrete instructions for the assistant.
const List<String> kFocusOptions = [
  'Keep my calendar organized',
  'Flag important emails',
  'Draft email replies for me',
  'Remind me of deadlines',
  'Summarize long emails & docs',
  'Schedule & reschedule meetings',
  'Organize my documents',
  'Help me follow up with people',
  'Plan my day',
];

/// Pushes the editor (used from Profile). Onboarding itself is shown by the gate.
Future<void> openPersonalization(BuildContext context, UserProfile? existing) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => OnboardingScreen(existing: existing, asEditor: true),
    ),
  );
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.existing, this.asEditor = false});

  final UserProfile? existing;
  final bool asEditor;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _nameController = TextEditingController();
  final _roleController = TextEditingController();
  final _goalsController = TextEditingController();
  final Set<String> _focus = {};
  String _tone = kTones.first;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameController.text = e.name;
      _roleController.text = e.role;
      _goalsController.text = e.goals;
      _focus.addAll(e.focus);
      if (kTones.contains(e.tone)) _tone = e.tone;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _roleController.dispose();
    _goalsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please tell Sophie your name.')),
      );
      return;
    }
    setState(() => _saving = true);
    final profile = UserProfile(
      name: _nameController.text.trim(),
      role: _roleController.text.trim(),
      focus: _focus.toList(),
      goals: _goalsController.text.trim(),
      tone: _tone,
    );
    try {
      await ref.read(personalizationStoreProvider).saveProfile(profile);
      ref.invalidate(userProfileProvider);
      if (!mounted) return;
      // When onboarding (not editor), the gate rebuilds into the app; when
      // editing, pop back. Either way the spinner goes away.
      if (widget.asEditor) Navigator.of(context).pop();
    } catch (e) {
      // Never leave the button stuck spinning — surface the error and reset.
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save your profile: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.asEditor ? 'Personalize Sophie' : 'Welcome to Sophie'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (!widget.asEditor) ...[
            Text('Let\'s set up your assistant',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
                'A few quick details so Sophie can help the way you want. You '
                'can change these any time, and Sophie will keep learning as you go.'),
            const SizedBox(height: 20),
          ],
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'What should Sophie call you?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _roleController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'A little about you (role, situation)',
              hintText: 'e.g. Founder of an early-stage startup',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          Text('What do you want Sophie to help with?',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Tap any that apply — Sophie uses these and keeps learning your '
            'preferences as you work together. You can change them later.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in kFocusOptions)
                FilterChip(
                  label: Text(option),
                  selected: _focus.contains(option),
                  onSelected: (on) => setState(() {
                    if (on) {
                      _focus.add(option);
                    } else {
                      _focus.remove(option);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _goalsController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Anything specific? (optional)',
              hintText: 'e.g. Flag anything from my manager Jane; never schedule '
                  'before 9am.',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _tone,
            decoration: const InputDecoration(
              labelText: 'Preferred style',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final t in kTones)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) => setState(() => _tone = v ?? kTones.first),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.asEditor ? 'Save' : 'Start using Sophie'),
          ),
        ],
      ),
    );
  }
}
