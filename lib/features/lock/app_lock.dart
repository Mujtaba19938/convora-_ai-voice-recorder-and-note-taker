import 'dart:async';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

/// How an unlock attempt ended.
enum AuthResult {
  success,
  failed,

  /// The phone has no screen lock (any more), so there's nothing to ask.
  unavailable,
}

/// The phone's own fingerprint, face or screen lock.
abstract interface class DeviceAuth {
  /// Whether the phone has a screen lock or biometrics to ask for.
  Future<bool> isAvailable();

  /// Asks for it, showing [reason].
  Future<AuthResult> authenticate(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<AuthResult> authenticate(String reason) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
      return ok ? AuthResult.success : AuthResult.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricHardware => AuthResult.unavailable,
        _ => AuthResult.failed,
      };
    } on PlatformException {
      return AuthResult.failed;
    }
  }
}

/// Test double: answers with [results] in turn, then [fallback].
class FakeDeviceAuth implements DeviceAuth {
  bool available = true;
  final results = <AuthResult>[];
  AuthResult fallback = AuthResult.success;
  final reasons = <String>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<AuthResult> authenticate(String reason) async {
    reasons.add(reason);
    return results.isEmpty ? fallback : results.removeAt(0);
  }
}

final deviceAuthProvider = Provider<DeviceAuth>((ref) => LocalDeviceAuth());

/// How long the app can be away before it locks again.
const relockAfter = Duration(seconds: 30);

/// Keeps the app behind the phone's lock when the user turned it on: on
/// launch, and on coming back after [relockAfter] away.
class AppLockGate extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  late bool _locked = ref.read(settingsProvider).appLock;
  bool _asking = false;
  DateTime? _leftAt;

  DateTime _now() => ref.read(clockProvider)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_unlock()));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The prompt itself (and the PIN screen) takes the app away.
    if (_asking) return;
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _leftAt ??= _now();
      case AppLifecycleState.resumed:
        final left = _leftAt;
        _leftAt = null;
        final recording = ref.read(recordingControllerProvider).isRecording;
        if (left == null ||
            _locked ||
            recording ||
            !ref.read(settingsProvider).appLock ||
            _now().difference(left) < relockAfter) {
          return;
        }
        setState(() => _locked = true);
        unawaited(_unlock());
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _unlock() async {
    if (_asking || !mounted) return;
    _asking = true;
    final reason = context.l10n.unlockReason;
    try {
      final result = await ref.read(deviceAuthProvider).authenticate(reason);
      if (!mounted) return;
      // With no screen lock left on the phone, the lock can't hold.
      if (result != AuthResult.failed) setState(() => _locked = false);
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Turning the lock off in Settings never locks; an unlocked app stays
    // open until it next goes away.
    final enabled = ref.watch(settingsProvider.select((s) => s.appLock));
    final locked = _locked && enabled;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Kept, so the screens open underneath come back as they were, but
        // not shown, read out or reachable.
        Offstage(
          offstage: locked,
          child: ExcludeSemantics(
            excluding: locked,
            child: TickerMode(enabled: !locked, child: widget.child),
          ),
        ),
        if (locked) _LockedView(onUnlock: () => unawaited(_unlock())),
      ],
    );
  }
}

class _LockedView extends StatelessWidget {
  const new({required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
    return Material(
      child: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              children: [
                const Spacer(),
                const ConvoraLogo(),
                const SizedBox(height: Space.xl),
                Icon(Icons.lock_outline_rounded, size: 40, color: tokens.brand),
                const SizedBox(height: Space.md),
                Semantics(
                  header: true,
                  child: Text(
                    l.lockedTitle,
                    style: text.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  l.lockedBody,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: onUnlock,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: Text(l.unlock),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(kMinTap + 8),
                    shape: const StadiumBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
