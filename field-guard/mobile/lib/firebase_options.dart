import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('FIELD GUARD mobile build only.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError('This Firebase configuration is for Android only.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAjfuJ4Pv7xSHtqVrom3mr7Xwi1d6D7qFc',
    appId: '1:410116232722:android:a0ef7c6abefad66a7a6acb',
    messagingSenderId: '410116232722',
    projectId: 'field-guard-4cbb8',
    storageBucket: 'field-guard-4cbb8.firebasestorage.app',
  );
}
