import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells the developers what went wrong when the app fails.
abstract interface class CrashReporter {
  /// Whether this build can send reports, so Settings knows to offer it.
  bool get isSupported;

  /// Turns sending on or off, and keeps it that way between launches.
  /// Turning it off also drops reports that weren't sent yet.
  Future<void> setEnabled({required bool enabled});

  /// Reports [error]. Nothing is sent while reports are off.
  Future<void> record(Object error, StackTrace? stack, {required bool fatal});
}

/// What a report may say about [error].
///
/// Many exceptions quote what they were working on: a FormatException holds
/// the text it couldn't read, which can be part of a transcript. So only
/// messages written by Flutter and Dart themselves are kept, and for
/// everything else just the kind of error.
String describeError(Object error) => switch (error) {
  FlutterError(:final message) => message.split('\n').first,
  StateError() || TypeError() => '$error',
  PlatformException(:final code) => 'PlatformException($code)',
  _ => '${error.runtimeType}',
};

/// Sends uncaught errors to [reporter], as well as to the log.
void reportUncaughtErrors(CrashReporter reporter) {
  final present = FlutterError.onError;
  FlutterError.onError = (details) {
    present?.call(details);
    if (details.silent) return;
    unawaited(reporter.record(details.exception, details.stack, fatal: true));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(reporter.record(error, stack, fatal: false));
    // Not handled: it still goes to the log.
    return false;
  };
}

/// Firebase Crashlytics. Crashes in Android code are caught by its own SDK.
class FirebaseCrashReporter implements CrashReporter {
  const new();

  FirebaseCrashlytics get _crashlytics => FirebaseCrashlytics.instance;

  @override
  bool get isSupported => true;

  @override
  Future<void> setEnabled({required bool enabled}) => _quietly(() async {
    await _crashlytics.setCrashlyticsCollectionEnabled(enabled);
    if (!enabled) await _crashlytics.deleteUnsentReports();
  });

  @override
  Future<void> record(Object error, StackTrace? stack, {required bool fatal}) =>
      _quietly(
        () => _crashlytics.recordError(
          describeError(error),
          stack,
          fatal: fatal,
          printDetails: false,
        ),
      );

  /// Reporting a failure must never cause another one.
  Future<void> _quietly(Future<void> Function() send) async {
    try {
      await send();
    } on Exception catch (e) {
      debugPrint('Crash report failed: ${e.runtimeType}');
    }
  }
}

/// For builds without crash reports.
class NoCrashReporter implements CrashReporter {
  const new();

  @override
  bool get isSupported => false;

  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  Future<void> record(
    Object error,
    StackTrace? stack, {
    required bool fatal,
  }) async {}
}

/// Remembers what it was told: for tests.
class FakeCrashReporter implements CrashReporter {
  @override
  bool isSupported = true;

  bool? enabled;
  final records = <({Object error, bool fatal})>[];

  @override
  Future<void> setEnabled({required bool enabled}) async =>
      this.enabled = enabled;

  @override
  Future<void> record(
    Object error,
    StackTrace? stack, {
    required bool fatal,
  }) async => records.add((error: error, fatal: fatal));
}

final crashReporterProvider = Provider<CrashReporter>(
  (ref) => const NoCrashReporter(),
);
