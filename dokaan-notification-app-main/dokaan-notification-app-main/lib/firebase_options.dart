// Generated directly from android/app/google-services.json for com.dokaan.orderapp.dokaan_order_app
// Do not commit if project policy keeps Firebase config files out of VCS.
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
    apiKey: 'AIzaSyCLlnSAb8cfrA2qTkUrS98Sjo4fgzXZg0I',
    appId: '1:739136196193:android:ce422f3f9b26cd7ec9e420',
    messagingSenderId: '739136196193',
    projectId: 'dokaan-9ab83',
    storageBucket: 'dokaan-9ab83.firebasestorage.app',
  );
}
