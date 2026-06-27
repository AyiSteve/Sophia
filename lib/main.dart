/// Purpose: App entry point — initialise Firebase + Crashlytics, mount the app.
/// Responsibilities: Bootstrap bindings, init Firebase, route uncaught errors to
/// Crashlytics, wrap in ProviderScope.
/// Dependencies: flutter, firebase_core, firebase_crashlytics, flutter_riverpod.
///
/// On iOS, `Firebase.initializeApp()` reads configuration from the bundled
/// `ios/Runner/GoogleService-Info.plist`. That file is provisioned from the
/// Firebase console (see SETUP_GOOGLE.md) — the app will not start without it.
library;

import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Centralized crash reporting: route uncaught Flutter + platform errors to
  // Crashlytics so beta failures can be diagnosed.
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  runApp(const ProviderScope(child: SophieApp()));
}
