import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'package:omw/firebase_options.dart';

/// Mirror of `lib/main.dart:_connectToFirebaseEmulators` (lines 83-92),
/// extracted so integration-test bindings can share the exact same wiring
/// without going through `lib/main.dart`'s production path (which activates
/// App Check and starts Remote Config, FCM, Hive cache, Crashlytics — none
/// of which make sense in a headless emulator-bound test).
///
/// Call once per test suite before any Firebase service is touched.
Future<void> initFirebaseForEmulator() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final host = defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : 'localhost';

  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFunctions.instanceFor(region: 'us-central1')
      .useFunctionsEmulator(host, 5001);
}

/// Signs out the current auth user between tests so each test starts clean.
/// We deliberately do NOT call Firestore.clearPersistence — it throws when
/// any listener is still attached, which is easy to hit in widget-pumping
/// flows. Each test should create a fresh auth user with a unique email
/// (see `createAndSignInTestUser` in seed.dart) so state collisions are
/// avoided at the data level rather than the client-cache level.
Future<void> signOutIfNeeded() async {
  if (FirebaseAuth.instance.currentUser != null) {
    await FirebaseAuth.instance.signOut();
  }
}
