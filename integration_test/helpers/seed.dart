import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Test-user factory. Creates a fresh Firebase Auth user on the emulator
/// with a random email so parallel suites do not collide. Returns the uid.
///
/// On the emulator, createUserWithEmailAndPassword skips email verification
/// entirely, so the returned user is immediately usable for signed-in
/// callable invocations.
Future<String> createAndSignInTestUser({String? emailPrefix}) async {
  // Always suffix with a timestamp so re-running tests against the same
  // (persistent) emulator state does not collide with users created in a
  // previous run. `emailPrefix` is for readability in emulator UI logs.
  final prefix = emailPrefix ?? 'test';
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
    email: '$prefix-$stamp@omw-test.invalid',
    password: 'integration-test-password-long-enough',
  );
  final uid = cred.user?.uid;
  if (uid == null) {
    throw StateError('createUserWithEmailAndPassword returned a null uid');
  }
  return uid;
}

/// Promotes the currently-signed-in user to admin by writing
/// `persons/{uid}.role = 'admin'` directly in Firestore. The `seedReferenceData`
/// callable checks the caller's role, so this has to happen before seeding.
///
/// Firestore rules on the emulator default to open (no rules file deployed in
/// the smoke config), so this write succeeds without additional setup.
Future<void> promoteToAdmin(String uid) async {
  await FirebaseFirestore.instance.collection('persons').doc(uid).set({
    'role': 'admin',
    'status': 'active',
    'created_at': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));
}

/// Calls `seedReferenceData` as the currently-signed-in user. Caller must be
/// `promoteToAdmin`'d first. Writes the seven reference collections
/// (sdgs, countries, international_days, badge_rules, funders, opportunities,
/// organizations) that onboarding + map + leaderboard screens read from.
Future<void> seedReferenceData() async {
  await FirebaseFunctions.instanceFor(region: 'us-central1')
      .httpsCallable('seedReferenceData')
      .call<Map<String, dynamic>>();
}

/// Deletes every document under the given collection paths. Used to reset
/// per-test state without restarting the emulator. Pass a list of top-level
/// collection names — this does not recurse into subcollections.
Future<void> wipeCollections(List<String> collections) async {
  for (final path in collections) {
    final snap = await FirebaseFirestore.instance.collection(path).get();
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    if (snap.docs.isNotEmpty) {
      await batch.commit();
    }
  }
}
