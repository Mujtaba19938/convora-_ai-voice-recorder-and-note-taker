import 'dart:async';

import 'package:convora/core/widgets/convora_logo.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/pill_button.dart';
import 'package:convora/features/auth/apple_button.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/auth/google_button.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/app_theme.dart';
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

  static String? validateName(AppLocalizations l, String? value) =>
      (value ?? '').trim().isEmpty ? l.enterName : null;

  static String? validateEmail(AppLocalizations l, String? value) =>
      _email.hasMatch((value ?? '').trim()) ? null : l.enterValidEmail;

  static String? validatePassword(
    AppLocalizations l,
    String? value,
    AuthMode mode,
  ) {
    final v = value ?? '';
    if (v.isEmpty) return l.enterPassword;
    if (mode == AuthMode.signUp && v.length < 8) return l.useAtLeast8;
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
      ref
          .read(usageDataProvider)
          .count(
            _signUp ? UsageEvent.signedUp : UsageEvent.signedIn(google: false),
          );
      // Signed in: the router moves on to the app.
      settings.completeOnboarding();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.localized(context.l10n));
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
    final l = context.l10n;
    if (AuthScreen.validateEmail(l, email) != null) {
      setState(() => _error = l.enterEmailFirst);
      _emailFocus.requestFocus();
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authServiceProvider).sendPasswordReset(email);
      if (mounted) {
        setState(() => _info = l.resetSent(email));
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.localized(context.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final l = context.l10n;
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
                    tooltip: l.back,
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
                  _signUp ? l.createAccountTitle : l.welcomeBackTitle,
                  style: text.headlineLarge?.copyWith(
                    color: tokens.headline,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    letterSpacing: AppTheme.tracking(context, -0.6),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                _signUp ? l.signUpBody : l.logInBody,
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
                segments: [
                  ButtonSegment(value: AuthMode.signUp, label: Text(l.signUp)),
                  ButtonSegment(value: AuthMode.logIn, label: Text(l.logIn)),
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
                            decoration: _field(
                              l.nameField,
                              Icons.person_outline,
                            ),
                            validator: (v) => AuthScreen.validateName(l, v),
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
                          decoration: _field(l.emailField, Icons.mail_outline),
                          validator: (v) => AuthScreen.validateEmail(l, v),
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
                          decoration: _field(l.password, Icons.lock_outline)
                              .copyWith(
                                helperText: _signUp ? l.atLeast8 : null,
                                suffixIcon: IconButton(
                                  tooltip: _showPassword
                                      ? l.hidePassword
                                      : l.showPassword,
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
                              AuthScreen.validatePassword(l, v, _mode),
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
                              child: Text(l.forgotPassword),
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
                  text: const AuthNotConfigured().localized(l),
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
                label: _signUp ? l.createAccount : l.logIn,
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
                const SizedBox(height: Space.sm),
                AppleSignInButton(enabled: !_busy),
              ],
              const SizedBox(height: Space.md),
              const LegalNotice(),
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
            context.l10n.orDivider,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.inkMuted),
          ),
        ),
        line,
      ],
    );
  }
}
