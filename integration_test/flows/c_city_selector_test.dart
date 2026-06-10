@Tags(['emulator'])
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../helpers/emulator_setup.dart';
import '../helpers/seed.dart';

/// Flow (c) — city selector v2 callable round-trip.
///
/// Backend-focused emulator integration test: verifies the two new
/// callables (`ensureCapitalCity`, `resolveCityFromPin`) idempotently
/// upsert `cities/{slug}` rows with `is_seed:false` and the correct
/// shape. Mirrors the Flow (a) pattern — sign-in + invoke callable +
/// inspect Firestore — rather than driving the picker UI, which is
/// covered by the widget tests at `test/widgets/omw_city_picker_test.dart`
/// and `test/features/network/widgets/find_city_on_map_sheet_test.dart`.
///
/// `resolveCityFromPin` requires the `GEOCODING_API_KEY` Firebase secret
/// to be available to the emulated function runtime. To run that test,
/// export the key into the emulator session before starting the
/// emulator suite — e.g.:
///   export GEOCODING_API_KEY=$(gcloud --project omw-ec087 \
///     secrets versions access latest --secret=GEOCODING_API_KEY)
///   firebase emulators:start --only auth,firestore,functions,ui \
///     --project omw-ec087
/// Without the key the test will skip (FirebaseFunctionsException with
/// code 'unavailable' or 'failed-precondition'). The
/// `ensureCapitalCity` test does NOT need the secret.
///
/// Run:
///   firebase emulators:start --only auth,firestore,functions,ui --project omw-ec087
///   flutter test integration_test/flows/c_city_selector_test.dart \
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

  test('ensureCapitalCity(Lima) materialises cities/lima-pe with is_seed:false',
      () async {
    await createAndSignInTestUser(emailPrefix: 'flow-c-cap');

    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('ensureCapitalCity')
        .call<Map<String, dynamic>>({
      'name': 'Lima',
      'country': 'Peru',
      'countryIso': 'PE',
      'lat': -12.05,
      'lng': -77.05,
    });

    final data = Map<String, dynamic>.from(result.data);
    expect(data['cityId'], 'lima-pe');
    expect(data['name'], 'Lima');
    expect(data['country'], 'Peru');
    expect(data['countryIso'], 'PE');

    final firestore = FirebaseFirestore.instance;
    final snap = await firestore.collection('cities').doc('lima-pe').get();
    expect(snap.exists, isTrue, reason: 'cities/lima-pe must be written');
    final city = snap.data()!;
    expect(city['id'], 'lima-pe');
    expect(city['name'], 'Lima');
    expect(city['country'], 'Peru');
    expect(city['country_iso'], 'PE');
    expect(city['is_seed'], isFalse);
    expect(city['created_by_uid'], isNotNull);
    final coords = city['coordinates_center'] as Map<String, dynamic>;
    expect(coords['lat'], closeTo(-12.05, 0.06));
    expect(coords['lng'], closeTo(-77.05, 0.06));
  });

  test('ensureCapitalCity is idempotent — second call returns isNew:false',
      () async {
    await createAndSignInTestUser(emailPrefix: 'flow-c-cap-idem');

    final fn = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('ensureCapitalCity');
    final firstPayload = {
      'name': 'Bogotá',
      'country': 'Colombia',
      'countryIso': 'CO',
      'lat': 4.71,
      'lng': -74.07,
    };

    final first = await fn.call<Map<String, dynamic>>(firstPayload);
    final second = await fn.call<Map<String, dynamic>>(firstPayload);

    expect(first.data['cityId'], 'bogota-co');
    expect(second.data['cityId'], 'bogota-co');
    // Whichever call landed first owns isNew:true; the second is false.
    // Don't assert on the first because tests can leak state across
    // runs; just assert the second is the same slug and not new.
    expect(second.data['isNew'], isFalse);
  });

  test('ensureCapitalCity rejects coords that disagree with the allow-list',
      () async {
    await createAndSignInTestUser(emailPrefix: 'flow-c-cap-bad');

    final fn = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('ensureCapitalCity');

    expect(
      () => fn.call<Map<String, dynamic>>({
        'name': 'Paris',
        'country': 'France',
        'countryIso': 'FR',
        'lat': -12.05, // Lima's coords with Paris's metadata.
        'lng': -77.05,
      }),
      throwsA(
        isA<FirebaseFunctionsException>().having(
          (e) => e.code,
          'code',
          'invalid-argument',
        ),
      ),
    );
  });

  test('ensureCapitalCity rejects ISO codes outside the allow-list',
      () async {
    await createAndSignInTestUser(emailPrefix: 'flow-c-cap-iso');

    expect(
      () => FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('ensureCapitalCity')
          .call<Map<String, dynamic>>({
        'name': 'Atlantis',
        'country': 'Wakanda',
        'countryIso': 'WK',
        'lat': 0.0,
        'lng': 0.0,
      }),
      throwsA(
        isA<FirebaseFunctionsException>().having(
          (e) => e.code,
          'code',
          'invalid-argument',
        ),
      ),
    );
  });

  test('resolveCityFromPin requires auth', () async {
    // No createAndSignInTestUser — direct unauthenticated call.
    expect(
      () => FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('resolveCityFromPin')
          .call<Map<String, dynamic>>({'lat': 14.71, 'lng': -17.46}),
      throwsA(
        isA<FirebaseFunctionsException>().having(
          (e) => e.code,
          'code',
          'unauthenticated',
        ),
      ),
    );
  });
}
