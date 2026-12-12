import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The signed-in person, as the app sees them.
@immutable
class AppUser {
  const new({
    required this.id,
    required this.email,
    this.name = '',
    this.hasPassword = true,
  });

  final String id;
  final String email;
  final String name;

  /// Whether the account can sign in with a password (else Google only).
  final bool hasPassword;

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.email == email &&
      other.name == name &&
      other.hasPassword == hasPassword;

  @override
  int get hashCode => Object.hash(id, email, name, hasPassword);
}

/// A sign-in problem the user can act on.
sealed class AuthFailure implements Exception {
  const new();

  String get message;

  @override
  String toString() => message;
}

final class AuthWrongCredentials extends AuthFailure {
  const new();

  @override
  String get message => 'Email or password is wrong.';
}

final class AuthEmailInUse extends AuthFailure {
  const new();

  @override
  String get message =>
      'An account with this email already exists. Log in instead.';
}

final class AuthWeakPassword extends AuthFailure {
  const new();

  @override
  String get message => 'Choose a longer password (at least 8 characters).';
}

final class AuthInvalidEmail extends AuthFailure {
  const new();

  @override
  String get message => "That email address doesn't look right.";
}

final class AuthTooManyAttempts extends AuthFailure {
  const new();

  @override
  String get message => 'Too many attempts. Wait a minute and try again.';
}

final class AuthNetworkFailure extends AuthFailure {
  const new();

  @override
  String get message => 'No connection. Check your internet and try again.';
}

/// The user closed the Google account picker; nothing to show.
final class AuthCancelled extends AuthFailure {
  const new();

  @override
  String get message => 'Sign-in was cancelled.';
}

final class AuthUseOtherMethod extends AuthFailure {
  const new();

  @override
  String get message =>
      'This email already has a password account. Log in with your password.';
}

final class AuthGoogleUnavailable extends AuthFailure {
  const new();

  @override
  String get message => "Google sign-in isn't available on this device.";
}

final class AuthNotConfigured extends AuthFailure {
  const new();

  @override
  String get message => "Sign-in isn't set up in this build yet.";
}

final class AuthUnknownFailure extends AuthFailure {
  const new([this.code = '']);

  final String code;

  @override
  String get message =>
      "Couldn't sign you in${code.isEmpty ? '' : ' ($code)'}. Try again.";
}

/// Email and password accounts.
///
/// Every method throws [AuthFailure] for anything the user should see.
abstract interface class AuthService {
  /// Whether accounts work in this build. When false the app runs without
  /// sign-in.
  bool get isAvailable;

  AppUser? get currentUser;

  /// Emits whenever the user signs in, out or changes their profile.
  Stream<AppUser?> get userChanges;

  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  });

  Future<AppUser> signIn({required String email, required String password});

  /// Signs in or up with a Google account. Throws [AuthCancelled] when the
  /// user closes the account picker.
  Future<AppUser> signInWithGoogle();

  Future<void> sendPasswordReset(String email);

  Future<void> signOut();

  /// Deletes the account. Firebase requires a recent sign-in for this, so a
  /// password account passes its [password]; a Google account passes null and
  /// is asked to pick the account again.
  ///
  /// [beforeDelete] runs once the user is confirmed and before the account
  /// goes; if it throws, the account is kept.
  Future<void> deleteAccount(
    String? password, {
    Future<void> Function()? beforeDelete,
  });

  /// A short-lived token proving who is signed in, for the AI backend.
  Future<String?> idToken();
}

/// Firebase Authentication.
class FirebaseAuthService implements AuthService {
  new({required this.googleServerClientId, FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  /// The project's web OAuth client ID, which Google sign-in needs to issue
  /// an ID token Firebase accepts.
  final String googleServerClientId;

  Future<void>? _googleReady;

  static AppUser? _toApp(User? user) => user == null
      ? null
      : AppUser(
          id: user.uid,
          email: user.email ?? '',
          name: user.displayName ?? '',
          hasPassword: user.providerData.any((p) => p.providerId == 'password'),
        );

  Future<GoogleSignInAccount> _pickGoogleAccount() async {
    final google = GoogleSignIn.instance;
    await (_googleReady ??= google.initialize(
      serverClientId: googleServerClientId,
    ));
    if (!google.supportsAuthenticate()) throw const AuthGoogleUnavailable();
    try {
      return await google.authenticate();
    } on GoogleSignInException catch (e, st) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthCancelled();
      }
      debugPrint('Google sign-in failed: ${e.code} ${e.description}\n$st');
      throw switch (e.code) {
        GoogleSignInExceptionCode.uiUnavailable =>
          const AuthGoogleUnavailable(),
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          const AuthNotConfigured(),
        _ => AuthUnknownFailure(e.code.name),
      };
    }
  }

  AuthCredential _credentialFor(GoogleSignInAccount account) {
    final idToken = account.authentication.idToken;
    if (idToken == null) throw const AuthUnknownFailure('no-id-token');
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  @override
  bool get isAvailable => true;

  @override
  AppUser? get currentUser => _toApp(_auth.currentUser);

  @override
  Stream<AppUser?> get userChanges => _auth.userChanges().map(_toApp);

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    await user.updateDisplayName(name.trim());
    await user.reload();
    return _toApp(_auth.currentUser ?? user)!;
  });

  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      _guard(() async {
        final credential = await _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        return _toApp(credential.user)!;
      });

  @override
  Future<AppUser> signInWithGoogle() async {
    final account = await _pickGoogleAccount();
    return await _guard(() async {
      final credential = await _auth.signInWithCredential(
        _credentialFor(account),
      );
      return _toApp(credential.user)!;
    });
  }

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> signOut() async {
    await _guard(_auth.signOut);
    // So the account picker shows again next time.
    if (_googleReady != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } on GoogleSignInException catch (e) {
        debugPrint('Google sign-out failed: ${e.code}');
      }
    }
  }

  @override
  Future<void> deleteAccount(
    String? password, {
    Future<void> Function()? beforeDelete,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final AuthCredential credential;
    if (password != null) {
      credential = EmailAuthProvider.credential(
        email: user.email ?? '',
        password: password,
      );
    } else {
      credential = _credentialFor(await _pickGoogleAccount());
    }
    await _guard(() => user.reauthenticateWithCredential(credential));
    await beforeDelete?.call();
    await _guard(user.delete);
    if (_googleReady != null) {
      try {
        await GoogleSignIn.instance.disconnect();
      } on GoogleSignInException catch (e) {
        debugPrint('Google disconnect failed: ${e.code}');
      }
    }
  }

  @override
  Future<String?> idToken() async {
    try {
      return await _auth.currentUser?.getIdToken();
    } on FirebaseException catch (e, st) {
      debugPrint('Getting an ID token failed: ${e.code}\n$st');
      return null;
    }
  }

  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on FirebaseAuthException catch (e, st) {
      debugPrint('Firebase auth failed: ${e.code}\n$st');
      throw mapFirebaseCode(e.code);
    } on FirebaseException catch (e, st) {
      debugPrint('Firebase failed: ${e.code}\n$st');
      throw mapFirebaseCode(e.code);
    }
  }

  /// Turns a Firebase error code into what the user is told.
  static AuthFailure mapFirebaseCode(String code) => switch (code) {
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' ||
    'invalid-login-credentials' => const AuthWrongCredentials(),
    'email-already-in-use' => const AuthEmailInUse(),
    'account-exists-with-different-credential' => const AuthUseOtherMethod(),
    'weak-password' => const AuthWeakPassword(),
    'invalid-email' => const AuthInvalidEmail(),
    'too-many-requests' => const AuthTooManyAttempts(),
    'network-request-failed' => const AuthNetworkFailure(),
    'operation-not-allowed' ||
    'configuration-not-found' => const AuthNotConfigured(),
    _ => AuthUnknownFailure(code),
  };
}

/// Used when the build has no Firebase config: the app runs without accounts.
class UnconfiguredAuthService implements AuthService {
  const new();

  @override
  bool get isAvailable => false;

  @override
  AppUser? get currentUser => null;

  @override
  Stream<AppUser?> get userChanges => const Stream.empty();

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  }) => Future.error(const AuthNotConfigured());

  @override
  Future<AppUser> signIn({required String email, required String password}) =>
      Future.error(const AuthNotConfigured());

  @override
  Future<AppUser> signInWithGoogle() => Future.error(const AuthNotConfigured());

  @override
  Future<void> sendPasswordReset(String email) =>
      Future.error(const AuthNotConfigured());

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount(
    String? password, {
    Future<void> Function()? beforeDelete,
  }) => Future.error(const AuthNotConfigured());

  @override
  Future<String?> idToken() async => null;
}

/// In-memory accounts for tests.
class FakeAuthService implements AuthService {
  new({this._user, this.isAvailable = true});

  @override
  final bool isAvailable;

  AppUser? _user;
  final _changes = StreamController<AppUser?>.broadcast();

  /// Email → password of accounts that exist.
  final accounts = <String, String>{};

  /// Thrown by the next call that can fail, then cleared.
  AuthFailure? nextError;

  final calls = <String>[];

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> get userChanges => _changes.stream;

  void _emit(AppUser? user) {
    _user = user;
    _changes.add(user);
  }

  void _throwIfScripted() {
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
  }

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    calls.add('signUp:$email');
    _throwIfScripted();
    if (accounts.containsKey(email)) throw const AuthEmailInUse();
    accounts[email] = password;
    final user = AppUser(id: 'uid-$email', email: email, name: name);
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn:$email');
    _throwIfScripted();
    if (accounts[email] != password) throw const AuthWrongCredentials();
    final user = AppUser(id: 'uid-$email', email: email);
    _emit(user);
    return user;
  }

  /// The account the fake Google picker returns; null means the user
  /// cancels.
  AppUser? googleAccount = const AppUser(
    id: 'uid-google',
    email: 'sara.google@example.com',
    name: 'Sara Google',
    hasPassword: false,
  );

  @override
  Future<AppUser> signInWithGoogle() async {
    calls.add('google');
    _throwIfScripted();
    final user = googleAccount;
    if (user == null) throw const AuthCancelled();
    _emit(user);
    return user;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    calls.add('reset:$email');
    _throwIfScripted();
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    _emit(null);
  }

  @override
  Future<void> deleteAccount(
    String? password, {
    Future<void> Function()? beforeDelete,
  }) async {
    calls.add('delete');
    _throwIfScripted();
    final email = _user?.email;
    if (password != null && accounts[email] != password) {
      throw const AuthWrongCredentials();
    }
    await beforeDelete?.call();
    accounts.remove(email);
    _emit(null);
  }

  @override
  Future<String?> idToken() async =>
      _user == null ? null : 'token-${_user!.id}';
}

/// Replaced in `main.dart` once Firebase is initialized.
final authServiceProvider = Provider<AuthService>(
  (ref) => const UnconfiguredAuthService(),
);

/// Who is signed in right now, or null.
class AuthController extends Notifier<AppUser?> {
  @override
  AppUser? build() {
    final service = ref.watch(authServiceProvider);
    final sub = service.userChanges.listen((user) => state = user);
    ref.onDispose(sub.cancel);
    return service.currentUser;
  }
}

final authProvider = NotifierProvider<AuthController, AppUser?>(
  AuthController.new,
);
