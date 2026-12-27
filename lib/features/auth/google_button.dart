import 'dart:async';
import 'dart:math' as math;

import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// "Continue with Google": signs in or up, then lets the router move on.
///
/// Hidden when this build has no accounts.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const new({required this.onError, super.key, this.enabled = true});

  /// Called with a message the user should see; a cancelled picker is
  /// silent.
  final ValueChanged<String> onError;

  final bool enabled;

  @override
  ConsumerState<GoogleSignInButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends ConsumerState<GoogleSignInButton> {
  bool _busy = false;

  Future<void> _signIn() async {
    // Read up front: once signed in the router may replace this screen.
    final auth = ref.read(authServiceProvider);
    final settings = ref.read(settingsProvider.notifier);
    final storedName = ref.read(settingsProvider).userName;
    setState(() => _busy = true);
    try {
      final user = await auth.signInWithGoogle();
      if (storedName.isEmpty && user.name.isNotEmpty) {
        settings.setUserName(user.name);
      }
      ref.read(usageDataProvider).count(UsageEvent.signedIn(google: true));
      settings.completeOnboarding();
    } on AuthCancelled {
      // The user closed the picker.
    } on AuthFailure catch (e) {
      if (mounted) widget.onError(e.localized(context.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(authServiceProvider).isAvailable) {
      return const SizedBox.shrink();
    }
    final tokens = AppTokens.of(context);
    return OutlinedButton(
      onPressed: widget.enabled && !_busy ? () => unawaited(_signIn()) : null,
      style: OutlinedButton.styleFrom(
        backgroundColor: tokens.surfaceCard,
        foregroundColor: tokens.ink,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        side: BorderSide(color: tokens.cardBorder),
        textStyle: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w500),
      ),
      child: _busy
          ? Semantics(
              label: context.l10n.working(context.l10n.continueWithGoogle),
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation(tokens.ink),
                ),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ExcludeSemantics(child: GoogleLogo(size: 20)),
                const SizedBox(width: Space.md),
                Flexible(
                  child: Text(
                    context.l10n.continueWithGoogle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
    );
  }
}

/// The four-colour Google "G", drawn so no image asset is needed.
class GoogleLogo extends StatelessWidget {
  const new({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _GPainter());
}

class _GPainter extends CustomPainter {
  const new();

  // Google brand colours.
  static const _blue = Color(0xFF4285F4);
  static const _green = Color(0xFF34A853);
  static const _yellow = Color(0xFFFBBC05);
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final rect = Rect.fromCircle(
      center: Offset(s / 2, s / 2),
      radius: (s - stroke) / 2,
    );
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double deg(double d) => d * math.pi / 180;

    // Angles run clockwise from 3 o'clock.
    canvas
      ..drawArc(rect, deg(-40), deg(-95), false, arc(_red))
      ..drawArc(rect, deg(-135), deg(-90), false, arc(_yellow))
      ..drawArc(rect, deg(135), deg(-90), false, arc(_green))
      ..drawArc(rect, deg(45), deg(-45), false, arc(_blue))
      // The bar of the G.
      ..drawRect(
        Rect.fromLTWH(s / 2, s / 2 - stroke / 2, s / 2 - stroke / 4, stroke),
        Paint()..color = _blue,
      );
  }

  @override
  bool shouldRepaint(_GPainter oldDelegate) => false;
}
