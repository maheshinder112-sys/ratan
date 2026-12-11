import 'package:firebase_core/firebase_core.dart';

/// Firebase console > Project settings > Your apps > Android app (com.learnandearn.hunt)
/// se ye 4 values yahan bharo.
const FirebaseOptions huntFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyCgVopapKmr7jSg4xsoNDVb_yQJ6Y5WUf4',
  appId: '1:164685858122:android:f9bcc0a90240f506116db3',
  messagingSenderId: '164685858122',
  projectId: 'hunt-37c4f',
);

bool get firebaseConfigured => !huntFirebaseOptions.apiKey.startsWith('PASTE');
