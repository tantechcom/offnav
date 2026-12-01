import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      default:
        throw UnsupportedError('Desteklenmeyen platform.');
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAP1D88p1vVWIoNrjjR9wxp82qAsxczxDs',
    appId: '1:6934176105:web:898a6e2824097f07835df8',
    messagingSenderId: '6934176105',
    projectId: 'offnav-9c214',
    authDomain: 'offnav-9c214.firebaseapp.com',
    storageBucket: 'offnav-9c214.firebasestorage.app',
    measurementId: 'G-5EF7QBLW9X',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyANVWbKE40y-wJQFzpvQxval8soHKw-hMI',
    appId: '1:6934176105:android:5b3787ae5c04158f835df8',
    messagingSenderId: '6934176105',
    projectId: 'offnav-9c214',
    storageBucket: 'offnav-9c214.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBk0iwYyB-A7GhYPDafXOlcVYmz-8UJ2pQ',
    appId: '1:6934176105:ios:ae8d7c7945e826f4835df8',
    messagingSenderId: '6934176105',
    projectId: 'offnav-9c214',
    storageBucket: 'offnav-9c214.firebasestorage.app',
    iosBundleId: 'com.offnav.offnav',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyBk0iwYyB-A7GhYPDafXOlcVYmz-8UJ2pQ',
    appId: '1:6934176105:ios:ae8d7c7945e826f4835df8',
    messagingSenderId: '6934176105',
    projectId: 'offnav-9c214',
    storageBucket: 'offnav-9c214.firebasestorage.app',
    iosBundleId: 'com.offnav.offnav',
  );
}
