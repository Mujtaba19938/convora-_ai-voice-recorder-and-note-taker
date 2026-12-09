// Firebase settings for project convora-1f685.
//
// Same shape as the file `flutterfire configure` writes, so running
//   flutterfire configure --project=convora-1f685 --platforms=android \
//     --android-package-name=com.convora.convora --out=lib/firebase_options.dart
// replaces it as is. These values identify the Firebase project; they are not
// secrets (they ship inside every Firebase app). Values come from the
// project's google-services.json. With an empty apiKey the app runs
// without sign-in.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCCWsR74QgAusquElQSz0VWVkFSMdIywjY',
    appId: '1:635761779842:android:4b413fc90ae5a15202409b',
    messagingSenderId: '635761779842',
    projectId: 'convora-1f685',
    storageBucket: 'convora-1f685.firebasestorage.app',
  );
}
