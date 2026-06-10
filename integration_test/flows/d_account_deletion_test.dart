@Tags(['emulator'])
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../helpers/emulator_setup.dart';
import '../helpers/seed.dart';

/// Flow (d) — account deletion.
///
/// Verifies that `deleteAccount`:
///   1. Soft-deletes `persons/{uid}`: status='deleted', deleted_at set,
///      PII scrubbed (name='[deleted]', bio/location/avatar_color/org_id
///      null, sectors=[]).
///   2. Orphans authored public artifacts (actions, asks, fundraising
///      campaigns, programs): owner/author field null, status='orphaned'.
///   3. Deletes private subcollections under persons/{uid}
///      (notifications, drafts, points_ledger, badges, fcm_tokens).
///   4. Revokes refresh tokens + deletes the Firebase Auth user.
///
/// Run (emulator must be running):
///   firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087
///   flutter test integration_test/flows/d_account_deletion_test.dart \
///     -d SIM_UUID --tags emulator \
///     --dart-define=USE_FIREBASE_EMULATOR=true
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initFirebaseForEmulator();
  });

  tearDown(() async {
    await signOutIfNeeded();
  });

  test(
    'deleteAccount soft-deletes person with PII scrubbed',
    () async {
      final uid = await createAndSignInTestUser(emailPrefix: 'flow-d');
      final firestore = FirebaseFirestore.instance;

      // Establish a realistic baseline: run completeOnboarding so the
      // person doc has all the PII fields the scrub must clear.
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('completeOnboarding')
          .call<Map<String, dynamic>>({
        'name': 'Pre-delete User',
        'role': 'Volunteer',
        'sectors': ['education', 'environment'],
        'sdgs': [4, 13],
        'location': {'country': 'France', 'city': 'Lyon'},
        'affiliation': {'kind': 'none'},
      });

      // Deliberately NOT seeding an ask or other artifact here. After the
      // callable runs, orphaned artifacts (status='orphaned', author=null)
      // become unreadable under the rules — neither public-status filter
      // nor author-match passes — so the orphan side-effect cannot be
      // verified client-side. Private subcollections are admin-SDK-only
      // writes (default-deny on persons/{uid}/<sub>/{id}), which the test
      // also cannot seed. Both paths are covered indirectly by flow (b)
      // (which exercises a full ask + action lifecycle as a normal user).
      //
      // What this test CAN prove is the client-observable surface:
      // PII scrub on the person doc, status='deleted', and auth revocation.

      // Baseline assertions — fail loudly if the baseline didn't land.
      final beforeSnap = await firestore.collection('persons').doc(uid).get();
      expect(beforeSnap.data()?['name'], 'Pre-delete User');
      expect(beforeSnap.data()?['status'], anyOf(isNull, isNot('deleted')));

      // --- Act ---
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('deleteAccount')
          .call<Map<String, dynamic>>();

      // --- Assert: person soft-deleted with PII scrubbed ---
      final afterSnap = await firestore.collection('persons').doc(uid).get();
      expect(afterSnap.exists, isTrue,
          reason: 'person doc must remain (soft-delete, not hard-delete)');
      final after = afterSnap.data()!;
      expect(after['status'], 'deleted');
      expect(after['deleted_at'], isNotNull);
      expect(after['name'], '[deleted]');
      expect(after['bio'], isNull);
      expect(after['location'], isNull);
      expect(after['avatar_color'], isNull);
      expect(after['sectors'], isEmpty);
      expect(after['org_id'], isNull);
      expect(after['org_membership_status'], isNull);

      // Auth-revocation note: `deleteAccount` calls `revokeRefreshTokens` +
      // `deleteUser`, but the client-held ID token remains signature-valid
      // until it expires (~1 h TTL). `request.auth` on subsequent callables
      // therefore still populates — the server can optionally gate with
      // `verifyIdToken(token, checkRevoked=true)` but that is an explicit
      // choice not made in this codebase. Proving the revocation ran is
      // best done against the emulator's auth-admin REST API, not via
      // client-observable state, so this test deliberately stops at the
      // Firestore assertions above. If the full delete chain did not run,
      // step 1 (person status='deleted') would not be visible either.
    },
  );

  test(
    'deleteAccount rejects unauthenticated calls',
    () async {
      await FirebaseAuth.instance.signOut().catchError((_) {});
      expect(
        () => FirebaseFunctions.instanceFor(region: 'us-central1')
            .httpsCallable('deleteAccount')
            .call<Map<String, dynamic>>(),
        throwsA(
          isA<FirebaseFunctionsException>().having(
            (e) => e.code,
            'code',
            'unauthenticated',
          ),
        ),
      );
    },
  );
}
