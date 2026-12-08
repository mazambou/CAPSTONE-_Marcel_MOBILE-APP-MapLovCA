import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:maplove/app.dart';
import 'package:maplove/config/commercial_catalog.dart';
import 'package:maplove/config/supabase_config.dart';
import 'package:maplove/services/billing_presentation.dart';
import 'package:maplove/services/billing_time.dart';
import 'package:maplove/services/native_billing_controller.dart';
import 'package:maplove/shared/widgets/billing_countdown.dart';
import 'native_billing_controller_test.dart'
    show MockNativeStore, MemoryBillingStorage;

void main() {
  setUpAll(() => initializeDateFormatting());
  test('Exact remaining durations never truncate a nearly complete day', () {
    final now = DateTime.utc(2026, 12, 8);
    expect(
      remainingBillingDuration(
        now.add(const Duration(days: 6, hours: 23, minutes: 59)),
        now,
        true,
      ),
      '6j 23h 59min',
    );
    expect(
      remainingBillingDuration(
        now.add(const Duration(hours: 23, minutes: 59)),
        now,
        true,
      ),
      '23h 59min',
    );
    expect(
      remainingBillingDuration(
        now.add(const Duration(hours: 2, minutes: 59, seconds: 59)),
        now,
        true,
      ),
      '2h 59min 59s',
    );
    expect(
      remainingBillingDuration(
        now.add(const Duration(minutes: 29, seconds: 59)),
        now,
        true,
      ),
      '29min 59s',
    );
    expect(
      billingTimeProgress(
        now,
        now.add(const Duration(hours: 1)),
        now.add(const Duration(minutes: 30)),
      ),
      0.5,
    );
    expect(
      billingTimeProgress(
        now,
        now.add(const Duration(hours: 1)),
        now.subtract(const Duration(minutes: 1)),
      ),
      0,
    );
  });
  test('Server timestamps preserve the instant, with one local conversion', () {
    final a = parseBillingDate('2026-12-15T03:05:00Z')!;
    final b = parseBillingDate('2026-12-14T22:05:00-05:00')!;
    expect(a.isAtSameMomentAs(b), true);
    expect(parseBillingDate('2026-12-15T03:05:00')!.isAtSameMomentAs(a), true);
    expect(formatBillingDate(a, 'fr_CA'), formatBillingDate(b, 'fr_CA'));
    expect(formatBillingDate(a, 'fr_CA'), contains('décembre 2026 à'));
    expect(formatBillingDate(null, 'fr'), '—');
  });
  for (final mode in [CommercialRenewal.automatic, CommercialRenewal.prepaid]) {
    for (final tier in [
      CommercialTier.plus,
      CommercialTier.vip,
      CommercialTier.platinum,
    ]) {
      test('$mode $tier keeps exact offers and sorts 1,3,6,12 months', () {
        final offers = billingOffersForMode(
          CommercialCatalog.offers.reversed,
          mode,
          tier,
        );
        expect(offers.map((o) => o.months), [1, 3, 6, 12]);
        expect(
          offers.every(
            (o) =>
                o.renewal == mode && o.tier == tier && o.playBasePlanId != null,
          ),
          true,
        );
        expect(offers.every(CommercialCatalog.offers.contains), true);
      });
    }
  }
  test(
    'Lower and overlapping memberships warn, independent consumables do not',
    () {
      expect(billingOfferNeedsWarning('vip', CommercialTier.plus), true);
      expect(billingOfferNeedsWarning('vip', CommercialTier.vip), true);
      expect(billingOfferNeedsWarning('vip', CommercialTier.platinum), false);
      expect(billingOfferNeedsWarning('platinum', null), false);
    },
  );
  testWidgets('Counter and progress update without replacing a server expiry', (
    tester,
  ) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BillingCountdown(
            startsAt: now,
            expiresAt: now.add(const Duration(minutes: 30)),
          ),
        ),
      ),
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Platinum details distinguish included and independent credits and activate only one Boost',
    (tester) async {
      var activations = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr'), Locale('en')],
          localizationsDelegates: const [
            MapLovLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: PlatinumBenefitsDetails(
              data: const {
                'boosts': 3,
                'boosts_used': 1,
                'super_likes': 29,
                'independent_super_likes': 34,
                'total_super_likes': 63,
              },
              onActivate: () => activations++,
            ),
          ),
        ),
      );
      expect(find.text('Super Likes Platinum : 29'), findsOneWidget);
      expect(find.text('Super Likes indépendants : 34'), findsOneWidget);
      expect(find.text('Total utilisable : 63'), findsOneWidget);
      expect(activations, 0);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(activations, 1);
    },
  );
  testWidgets('Toggle hides incompatible offers and clears their selection', (
    tester,
  ) async {
    SupabaseConfig.forceUiOnlyForTesting = true;
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final billing = NativeBillingController(
      android: true,
      web: false,
      userId: () => 'fixture',
      googlePurchasesEnabled: false,
      gateway: MockNativeStore(),
      storage: MemoryBillingStorage(),
      verify: (_) async => {},
      registerGoogleIdentity: () async => 'fixture',
      googleBasePlan: (_) async => null,
      canStartMembership: () async => true,
    );
    await billing.initialize();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: const [
          MapLovLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: GooglePlayPlansScreen(controller: billing),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<CommercialRenewal>), findsNothing);
    expect(find.byKey(const Key('play_offer_plus-monthly')), findsNothing);
    final membership = find.byKey(const Key('play_membership_plus'));
    await tester.scrollUntilVisible(membership, 200);
    final chooseMembership = find.descendant(
      of: membership,
      matching: find.byType(FilledButton),
    );
    await tester.ensureVisible(chooseMembership);
    await tester.pumpAndSettle();
    await tester.tap(chooseMembership);
    await tester.pumpAndSettle();
    final monthly = find.byKey(const Key('play_offer_plus-monthly'));
    await tester.scrollUntilVisible(
      monthly,
      100,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(monthly);
    await tester.pump();
    expect(tester.widget<MapLovStoreOfferCard>(monthly).selected, true);
    await tester.scrollUntilVisible(
      find.byType(SegmentedButton<CommercialRenewal>),
      -150,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Prépayé').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('play_offer_plus-monthly')), findsNothing);
    final prepaid = find.byKey(const Key('play_offer_plus-prepaid-1m'));
    await tester.scrollUntilVisible(
      prepaid,
      100,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    expect(tester.widget<MapLovStoreOfferCard>(prepaid).selected, false);
    expect(billing.googleOffers, hasLength(34));
    await tester.pumpWidget(const SizedBox());
    billing.dispose();
  });
  for (final enabled in [true, false]) {
    testWidgets(
      'Second offer tap continues only when purchases enabled: $enabled',
      (tester) async {
        SupabaseConfig.forceUiOnlyForTesting = true;
        tester.view.physicalSize = const Size(900, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = MockNativeStore();
        final billing = NativeBillingController(
          android: true,
          web: false,
          userId: () => 'fixture',
          googlePurchasesEnabled: enabled,
          gateway: store,
          storage: MemoryBillingStorage(),
          verify: (_) async => {},
          registerGoogleIdentity: () async => 'fixture',
          googleBasePlan: (_) async => null,
          canStartMembership: () async => true,
        );
        await billing.initialize();
        await tester.pumpWidget(
          MaterialApp(home: GooglePlayPlansScreen(controller: billing)),
        );
        await tester.pumpAndSettle();
        final monthly = find.byKey(const Key('play_offer_boost_30min'));
        await tester.scrollUntilVisible(monthly, 100);
        await tester.tap(monthly);
        await tester.pump();
        expect(tester.widget<MapLovStoreOfferCard>(monthly).selected, true);
        expect(find.byType(AlertDialog), findsNothing);
        expect(store.launched, isEmpty);
        // A different plan is selected without opening checkout.
        final other = find.byKey(const Key('play_offer_boost_3h'));
        await tester.scrollUntilVisible(other, 100);
        await tester.tap(other);
        await tester.pump();
        expect(tester.widget<MapLovStoreOfferCard>(other).selected, true);
        expect(find.byType(AlertDialog), findsNothing);
        final tapAgain = tester.widget<MapLovStoreOfferCard>(other).onSelected!;
        tapAgain();
        tapAgain();
        await tester.pumpAndSettle();
        expect(
          find.byType(AlertDialog),
          enabled ? findsOneWidget : findsNothing,
        );
        expect(store.launched, isEmpty);
        if (enabled) {
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Continue with Google Play'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(store.launched, hasLength(1));
        }
        await tester.pumpWidget(const SizedBox());
        billing.dispose();
      },
    );
  }
}
