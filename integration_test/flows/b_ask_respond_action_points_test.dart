@Tags(['emulator'])
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../helpers/emulator_setup.dart';
import '../helpers/seed.dart';

/// Flow (b) — post ask → another user responds → action completes → points.
///
/// Exercises the full Phase 4 chain plus the `onActionComplete` trigger:
///   1. User A signs up + onboards + posts an ask (direct Firestore write —
///      rules enforce `author_person_id == uid()`).
///   2. User B signs up + onboards + calls `respondToAsk` → response written,
///      `asks/{askId}.response_count` incremented.
///   3. User B creates an action owned by B + ask_id=askId (direct write),
///      then calls `linkAskToAction` → ask.spawned_action_ids appends the
///      action id.
///   4. User B marks the action `completed` → `onActionComplete` trigger
///      awards `points_reward` points via `points_ledger/{id}` and auto-
///      fulfils the ask (since every spawned action is now complete).
///
/// The endorsement sub-flow from the PRD spec is deliberately out of scope
/// here — endorsement rules require a pre-accepted `connections/{id}` edge,
/// and seeding that requires separate callable or admin paths not yet
/// scoped.
///
/// Run (emulator must be running):
///   firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087
///   flutter test integration_test/flows/b_ask_respond_action_points_test.dart \
///     -d SIM_UUID --tags emulator \
///     --dart-define=USE_FIREBASE_EMULATOR=true

/// Polls `query` until at least one doc matches or `timeout` elapses.
/// Cloud-Functions triggers fire asynchronously; tests cannot synchronously
/// await trigger completion, so the assertion style is: act, then poll for
/// the trigger's side-effect with a generous deadline.
Future<QueryDocumentSnapshot<Map<String, dynamic>>?> _waitForFirstMatch(
  Query<Map<String, dynamic>> query, {
  Duration timeout = const Duration(seconds: 15),
  Duration interval = const Duration(milliseconds: 250),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final snap = await query.limit(1).get();
    if (snap.docs.isNotEmpty) return snap.docs.first;
    await Future<void>.delayed(interval);
  }
  return null;
}

/// Polls `docRef` until the predicate matches or the deadline elapses.
Future<DocumentSnapshot<Map<String, dynamic>>?> _waitForDocMatching(
  DocumentReference<Map<String, dynamic>> docRef,
  bool Function(Map<String, dynamic> data) predicate, {
  Duration timeout = const Duration(seconds: 15),
  Duration interval = const Duration(milliseconds: 250),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final snap = await docRef.get();
    final data = snap.data();
    if (data != null && predicate(data)) return snap;
    await Future<void>.delayed(interval);
  }
  return null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initFirebaseForEmulator();
  });

  tearDown(() async {
    await signOutIfNeeded();
  });

  test(
    'ask -> respondToAsk -> linkAskToAction -> action completes -> points awarded + ask fulfilled',
    () async {
      final firestore = FirebaseFirestore.instance;
      final functions = FirebaseFunctions.instanceFor(region: 'us-central1');

      // --- User A: sign up, onboard, post ask ---
      final uidA = await createAndSignInTestUser(emailPrefix: 'flow-b-a');
      await functions
          .httpsCallable('completeOnboarding')
          .call<Map<String, dynamic>>({
        'name': 'Asker',
        'role': 'Volunteer',
        'sectors': ['education'],
        'sdgs': [4],
        'location': {'country': 'France'},
        'affiliation': {'kind': 'none'},
      });

      final askRef = firestore.collection('asks').doc();
      await askRef.set({
        'id': askRef.id,
        'author_person_id': uidA,
        'title': 'Need help running a workshop',
        'description': 'Integration test ask.',
        'status': 'open',
        'visibility': 'public',
        'sdgs': [4],
        'location': {'country': 'France'},
        'response_count': 0,
        'spawned_action_ids': <String>[],
        'created_at': FieldValue.serverTimestamp(),
      });

      // --- User B: sign up, onboard, respond to ask ---
      await FirebaseAuth.instance.signOut();
      final uidB = await createAndSignInTestUser(emailPrefix: 'flow-b-b');
      await functions
          .httpsCallable('completeOnboarding')
          .call<Map<String, dynamic>>({
        'name': 'Helper',
        'role': 'Volunteer',
        'sectors': ['education'],
        'sdgs': [4],
        'location': {'country': 'France'},
        'affiliation': {'kind': 'none'},
      });

      await functions.httpsCallable('respondToAsk').call<Map<String, dynamic>>({
        'askId': askRef.id,
        'message': 'I can help with the workshop.',
      });

      // After respondToAsk, asks/{askId}.response_count should be 1 and
      // asks/{askId}/responses/{uidB} should exist.
      final askAfterResponse = await askRef.get();
      expect(askAfterResponse.data()?['response_count'], 1);
      final responseSnap =
          await askRef.collection('responses').doc(uidB).get();
      expect(responseSnap.exists, isTrue,
          reason: 'respondToAsk must write asks/{askId}/responses/{uid}');

      // --- User B creates an action linked to the ask ---
      final actionRef = firestore.collection('actions').doc();
      await actionRef.set({
        'id': actionRef.id,
        'owner_person_id': uidB,
        'ask_id': askRef.id,
        'title': 'Run the workshop for Asker',
        'description': 'Integration test action.',
        'status': 'pending',
        'visibility': 'public',
        'sdgs': [4],
        'location': {'country': 'France'},
        'participant_ids': <String>[],
        'points_reward': 50,
        'created_at': FieldValue.serverTimestamp(),
      });

      await functions
          .httpsCallable('linkAskToAction')
          .call<Map<String, dynamic>>({
        'askId': askRef.id,
        'actionId': actionRef.id,
      });

      final askAfterLink = await askRef.get();
      expect(askAfterLink.data()?['spawned_action_ids'], contains(actionRef.id));

      // --- User B completes the action, triggering onActionComplete ---
      await actionRef.update({
        'status': 'completed',
        'updated_at': FieldValue.serverTimestamp(),
      });

      // --- Trigger assertions (async, polled) ---

      // points_ledger entry for User B with event_type='action_completed'.
      final ledgerDoc = await _waitForFirstMatch(
        firestore
            .collection('points_ledger')
            .where('person_id', isEqualTo: uidB)
            .where('event_type', isEqualTo: 'action_completed')
            .where('subject_id', isEqualTo: actionRef.id),
      );
      expect(ledgerDoc, isNotNull,
          reason: 'onActionComplete must write points_ledger/{id} for owner');
      expect(ledgerDoc!.data()['points'], 50,
          reason: 'owner receives full points_reward (50)');

      // action.points_awarded_at set (idempotency sentinel).
      final actionFinal = await _waitForDocMatching(
        actionRef,
        (d) => d['points_awarded_at'] != null,
      );
      expect(actionFinal, isNotNull,
          reason: 'onActionComplete must stamp points_awarded_at');

      // ask auto-fulfilled (every spawned action completed).
      final askFulfilled = await _waitForDocMatching(
        askRef,
        (d) => d['status'] == 'fulfilled',
      );
      expect(askFulfilled, isNotNull,
          reason: 'ask must auto-fulfil when every spawned action completes');
      expect(askFulfilled!.data()!['fulfilled_at'], isNotNull);
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
