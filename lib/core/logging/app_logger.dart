/// Purpose: Structured developer console logging. Thin wrapper over
/// dart:developer so logging is centralized and easy to redirect later.
/// Responsibilities: Emit dev logs. NEVER log private user content (bodies,
/// document text, calendar descriptions, tokens, AI prompts/responses).
/// Dependencies: dart:developer.
library;

import 'dart:developer' as developer;

class AppLogger {
  AppLogger._();

  static void info(String message, {String name = 'sophie'}) {
    developer.log(message, name: name, level: 800);
  }

  static void error(String message, {String name = 'sophie', Object? error}) {
    developer.log(message, name: name, level: 1000, error: error);
  }
}
