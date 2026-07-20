/// Purpose: Tracks Claude token usage (and an estimated cost) across the session
/// — totals and a per-model breakdown — for the developer/monitoring screen.
/// Responsibilities: accumulate input/output tokens per model; estimate cost.
/// Session-scoped (resets on restart); a later sink can persist it.
/// Dependencies: flutter_riverpod.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

final tokenUsageProvider = Provider<TokenUsageService>((ref) => TokenUsageService());

/// USD per 1M tokens, (input, output). Unknown models fall back to Opus rates.
const Map<String, (double, double)> _rates = {
  'claude-opus-4-8': (5.0, 25.0),
  'claude-opus-4-7': (5.0, 25.0),
  'claude-sonnet-5': (3.0, 15.0),
  'claude-sonnet-4-6': (3.0, 15.0),
  'claude-haiku-4-5': (1.0, 5.0),
};
const (double, double) _defaultRate = (5.0, 25.0);

/// Estimated USD cost for a single call, using the same rate table the session
/// counter uses. Shared so on-device and Firestore-aggregated cost agree.
double tokenCostUsd(String model, int input, int output) {
  final rate = _rates[model] ?? _defaultRate;
  return input / 1e6 * rate.$1 + output / 1e6 * rate.$2;
}

class ModelUsage {
  ModelUsage(this.model);
  final String model;
  int requests = 0;
  int inputTokens = 0;
  int outputTokens = 0;

  double get costUsd {
    final rate = _rates[model] ?? _defaultRate;
    return inputTokens / 1e6 * rate.$1 + outputTokens / 1e6 * rate.$2;
  }
}

class TokenUsageService {
  final Map<String, ModelUsage> _byModel = {};

  void record({required String model, required int input, required int output}) {
    if (input == 0 && output == 0) return;
    final usage = _byModel.putIfAbsent(model, () => ModelUsage(model));
    usage.requests += 1;
    usage.inputTokens += input;
    usage.outputTokens += output;
  }

  List<ModelUsage> get byModel => _byModel.values.toList()
    ..sort((a, b) => b.costUsd.compareTo(a.costUsd));

  int get requests => _byModel.values.fold(0, (s, u) => s + u.requests);
  int get inputTokens => _byModel.values.fold(0, (s, u) => s + u.inputTokens);
  int get outputTokens => _byModel.values.fold(0, (s, u) => s + u.outputTokens);
  int get totalTokens => inputTokens + outputTokens;
  double get estimatedCostUsd =>
      _byModel.values.fold(0.0, (s, u) => s + u.costUsd);
}
