@Tags(['emulator'])
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../helpers/emulator_setup.dart';
import '../helpers/seed.dart';

/// Flow (a) — sign-in → onboard (Create org) → home.
///
/// Scope (backend-focused): verifies that a signed-in user invoking the
/// `completeOnboarding` callable with `affiliation.kind='created'` produces
/// the Phase 9 atomic write — `persons/{uid}`, `organizations/{orgId}`, and
/// `memberships/{uid}_{orgId}` — in one transaction with denormalized
/// cross-references. The UI-driven variant (pumping OmwApp and tapping
/// through the onboarding screens) is deliberately out of scope for this
/// sitting; widget tests already cover the form state machine, and the
/// value of the integration test is proving the app+emulator+callable glue.
///
/// Run (emulator must be running):
///   firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087
///   flutter test integration_test/flows/a_signin_onboard_home_test.dart \
///     --tags emulator \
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
    'completeOnboarding with affiliation.kind=created writes all three docs',
    () async {
      final uid = await createAndSignInTestUser(emailPrefix: 'flow-a-created');

      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('completeOnboarding');

      final result = await callable.call<Map<String, dynamic>>({
        'name': 'Integration Test User',
        'role': 'Volunteer',
        'sectors': ['education'],
        'sdgs': [4, 10],
        'location': {'country': 'France', 'city': 'Paris'},
        'affiliation': {
          'kind': 'created',
          'name': 'Integration Test Org',
          'type': 'ngo',
        },
      });

      // The callable should return the fresh orgId so the client can route
      // to the new org's detail page without an extra round-trip.
      final resultData = Map<String, dynamic>.from(result.data);
      expect(
        resultData['orgId'],
        isA<String>(),
        reason: 'completeOnboarding must return the generated orgId',
      );
      final orgId = resultData['orgId'] as String;
      expect(orgId, isNotEmpty);

      final firestore = FirebaseFirestore.instance;

      // (1) persons/{uid} exists with the submitted profile fields and is
      // denormalized with org_id + org_membership_status.
      final personSnap = await firestore.collection('persons').doc(uid).get();
      expect(personSnap.exists, isTrue, reason: 'persons/{uid} must exist');
      final person = personSnap.data()!;
      expect(person['name'], 'Integration Test User');
      expect(person['role'], 'Volunteer');
      expect(person['sectors'], ['education']);
      expect(person['sdgs'], [4, 10]);
      expect(person['org_id'], orgId);
      expect(person['org_membership_status'], 'active');

      // (2) organizations/{orgId} exists, stamped with the caller as founder.
      final orgSnap =
          await firestore.collection('organizations').doc(orgId).get();
      expect(orgSnap.exists, isTrue, reason: 'organizations/{orgId} must exist');
      final org = orgSnap.data()!;
      expect(org['name'], 'Integration Test Org');
      expect(org['type'], 'ngo');
      expect(org['created_by_person_id'], uid);
      expect(org['membership_policy'], 'approval_required');
      expect(org['member_count'], 1);

      // (3) memberships/{uid}_{orgId} exists with founder role + active status.
      final membershipId = '${uid}_$orgId';
      final memberSnap =
          await firestore.collection('memberships').doc(membershipId).get();
      expect(
        memberSnap.exists,
        isTrue,
        reason: 'memberships/{uid}_{orgId} must exist',
      );
      final membership = memberSnap.data()!;
      expect(membership['person_id'], uid);
      expect(membership['org_id'], orgId);
      expect(membership['status'], 'active');
      expect(membership['role'], 'founder');
    },
  );

  test(
    'completeOnboarding with affiliation.kind=none writes only persons/{uid}',
    () async {
      final uid = await createAndSignInTestUser(emailPrefix: 'flow-a-none');

      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('completeOnboarding')
          .call<Map<String, dynamic>>({
        'name': 'Solo User',
        'role': 'Volunteer',
        'sectors': ['environment'],
        'sdgs': [13],
        'location': {'country': 'France'},
        'affiliation': {'kind': 'none'},
      });

      final firestore = FirebaseFirestore.instance;

      final personSnap = await firestore.collection('persons').doc(uid).get();
      expect(personSnap.exists, isTrue);
      final person = personSnap.data()!;
      expect(person['name'], 'Solo User');
      expect(
        person['org_id'],
        anyOf(isNull, isEmpty),
        reason: 'affiliation.kind=none must not denormalize an org_id',
      );

      // No org was requested, so no membership edge should have been written
      // for this user.
      final memberships = await firestore
          .collection('memberships')
          .where('person_id', isEqualTo: uid)
          .get();
      expect(memberships.docs, isEmpty);
    },
  );

  test(
    'completeOnboarding rejects unauthenticated calls',
    () async {
      // Explicitly sign out so the callable sees no auth context.
      await FirebaseAuth.instance.signOut().catchError((_) {});

      expect(
        () => FirebaseFunctions.instanceFor(region: 'us-central1')
            .httpsCallable('completeOnboarding')
            .call<Map<String, dynamic>>({
          'name': 'Anonymous',
          'role': 'Volunteer',
          'sectors': ['x'],
          'sdgs': [1],
          'location': {'country': 'France'},
          'affiliation': {'kind': 'none'},
        }),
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
