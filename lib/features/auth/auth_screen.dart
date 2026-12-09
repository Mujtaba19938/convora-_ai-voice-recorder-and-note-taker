import 'dart:async';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/pill_button.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/auth/google_button.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

enum AuthMode { signUp, logIn }

/// Sign up or log in with email and password.
class AuthScreen extends ConsumerStatefulWidget {
  const new({super.key, this.initialMode = AuthMode.signUp});

  final AuthMode initialMode;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? validateName(String? value) =>
      (value ?? '').trim().isEmpty ? 'Enter your name' : null;

  static String? validateEmail(String? value) =>
      _email.hasMatch((value ?? '').trim()) ? null : 'Enter a valid email';

  static String? validatePassword(String? value, AuthMode mode) {
    final v = value ?? '';
    if (v.isEmpty) return 'Enter your password';
    if (mode == AuthMode.signUp && v.length < 8) {
      return 'Use at least 8 characters';
    }
    return null;
  }

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  late AuthMode _mode = widget.initialMode;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool get _signUp => _mode == AuthMode.signUp;

  void _setMode(AuthMode mode) => setState(() {
    _mode = mode;
    _error = null;
    _info = null;
    _form.currentState?.reset();
  });

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _info = null;
    });
    if (!(_form.currentState?.validate() ?? false)) return;
    final auth = ref.read(authServiceProvider);
    // Read everything up front: once signed in, the router may replace
    // this screen while the code below still runs.
    final settings = ref.read(settingsProvider.notifier);
    final storedName = ref.read(settingsProvider).userName;
    setState(() => _busy = true);
    try {
      final AppUser user;
      if (_signUp) {
        user = await auth.signUp(
          name: _name.text,
          email: _email.text,
          password: _password.text,
        );
      } else {
        user = await auth.signIn(email: _email.text, password: _password.text);
      }
      if (_signUp) {
        settings.setUserName(_name.text);
      } else if (storedName.isEmpty && user.name.isNotEmpty) {
        settings.setUserName(user.name);
      }
      // Signed in: the router moves on to the app.
      settings.completeOnboarding();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    setState(() {
      _error = null;
      _info = null;
    });
    final email = _email.text.trim();
    if (AuthScreen.validateEmail(email) != null) {
      setState(() => _error = 'Enter your email above first.');
      _emailFocus.requestFocus();
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).sendPasswordReset(email);
      if (mounted) {
        setState(
          () => _info = 'If $email has an account, a reset link is on its way.',
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final available = ref.watch(authServiceProvider).isAvailable;

    return Scaffold(
      body: GradientBackground(
        colors: tokens.onboardingGradient,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.xl - 4,
              Space.sm,
              Space.xl - 4,
              Space.xl,
            ),
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Back',
                    onPressed: () => context.go('/welcome'),
                  ),
                  const Spacer(),
                  const ConvoraLogo(),
                  const Spacer(),
                  const SizedBox(width: kMinTap),
                ],
              ),
              const SizedBox(height: Space.xxl),
              Semantics(
                header: true,
                child: Text(
                  _signUp ? 'Create Your\nAccount.' : 'Welcome\nBack.',
                  style: text.headlineLarge?.copyWith(
                    color: tokens.headline,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                _signUp
                    ? 'Sign up to keep your recordings, transcripts and '
                          'summaries tied to you.'
                    : 'Log in to pick up where you left off.',
                style: text.bodyLarge?.copyWith(
                  color: tokens.inkMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: Space.xl),
              SegmentedButton<AuthMode>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  backgroundColor: tokens.surfaceCard.withValues(alpha: 0.7),
                  selectedBackgroundColor: tokens.inkButton,
                  selectedForegroundColor: tokens.onInkButton,
                  foregroundColor: tokens.ink,
                  side: BorderSide(color: tokens.cardBorder),
                  minimumSize: const Size.fromHeight(kMinTap),
                ),
                segments: const [
                  ButtonSegment(value: AuthMode.signUp, label: Text('Sign up')),
                  ButtonSegment(value: AuthMode.logIn, label: Text('Log in')),
                ],
                selected: {_mode},
                onSelectionChanged: _busy ? null : (s) => _setMode(s.first),
              ),
              const SizedBox(height: Space.lg),
              GlassSurface(
                tint: tokens.surfaceCard.withValues(alpha: 0.9),
                radius: Radii.md,
                padding: const EdgeInsets.all(Space.lg),
                child: AutofillGroup(
                  child: Form(
                    key: _form,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_signUp) ...[
                          TextFormField(
                            controller: _name,
                            enabled: !_busy,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            maxLength: 40,
                            decoration: _field('Name', Icons.person_outline),
                            validator: AuthScreen.validateName,
                            onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                          ),
                          const SizedBox(height: Space.sm),
                        ],
                        TextFormField(
                          controller: _email,
                          focusNode: _emailFocus,
                          enabled: !_busy,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          decoration: _field('Email', Icons.mail_outline),
                          validator: AuthScreen.validateEmail,
                          onFieldSubmitted: (_) =>
                              _passwordFocus.requestFocus(),
                        ),
                        const SizedBox(height: Space.md),
                        TextFormField(
                          controller: _password,
                          focusNode: _passwordFocus,
                          enabled: !_busy,
                          obscureText: !_showPassword,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: [
                            if (_signUp)
                              AutofillHints.newPassword
                            else
                              AutofillHints.password,
                          ],
                          decoration: _field('Password', Icons.lock_outline)
                              .copyWith(
                                helperText: _signUp
                                    ? 'At least 8 characters'
                                    : null,
                                suffixIcon: IconButton(
                                  tooltip: _showPassword
                                      ? 'Hide password'
                                      : 'Show password',
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                ),
                              ),
                          validator: (v) =>
                              AuthScreen.validatePassword(v, _mode),
                          onFieldSubmitted: (_) => unawaited(_submit()),
                        ),
                        if (!_signUp)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => unawaited(_forgotPassword()),
                              style: TextButton.styleFrom(
                                foregroundColor: tokens.brand,
                              ),
                              child: const Text('Forgot password?'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!available) ...[
                const SizedBox(height: Space.md),
                _Notice(
                  text: const AuthNotConfigured().message,
                  color: tokens.inkMuted,
                  icon: Icons.info_outline_rounded,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: Space.md),
                _Notice(
                  text: _error!,
                  color: tokens.recordDot,
                  icon: Icons.error_outline_rounded,
                ),
              ],
              if (_info != null) ...[
                const SizedBox(height: Space.md),
                _Notice(
                  text: _info!,
                  color: tokens.brand,
                  icon: Icons.mark_email_read_outlined,
                ),
              ],
              const SizedBox(height: Space.xl),
              InkPillButton(
                label: _signUp ? 'Create account' : 'Log in',
                busy: _busy,
                onPressed: () => unawaited(_submit()),
              ),
              if (available) ...[
                const SizedBox(height: Space.md),
                const _OrDivider(),
                const SizedBox(height: Space.md),
                GoogleSignInButton(
                  enabled: !_busy,
                  onError: (message) => setState(() {
                    _info = null;
                    _error = message;
                  }),
                ),
              ],
              const SizedBox(height: Space.md),
              Text(
                'By continuing you agree to the Terms and Privacy Policy.',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _field(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    counterText: '',
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.sm)),
  );
}

class _Notice extends StatelessWidget {
  const new({required this.text, required this.color, required this.icon});

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A hairline with "or" in the middle, between the form and Google.
class _OrDivider extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final line = Expanded(child: Divider(color: tokens.cardBorder));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Text(
            'or',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.inkMuted),
          ),
        ),
        line,
      ],
    );
  }
}
