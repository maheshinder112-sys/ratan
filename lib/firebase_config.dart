import 'package:firebase_core/firebase_core.dart';

/// Firebase console > Project settings > Your apps > Android app (com.learnandearn.hunt)
/// se ye 4 values yahan bharo.
const FirebaseOptions huntFirebaseOptions = FirebaseOptions(
  apiKey: 'PASTE_API_KEY',
  appId: 'PASTE_APP_ID',
  messagingSenderId: 'PASTE_SENDER_ID',
  projectId: 'PASTE_PROJECT_ID',
);

bool get firebaseConfigured => !huntFirebaseOptions.apiKey.startsWith('PASTE');
