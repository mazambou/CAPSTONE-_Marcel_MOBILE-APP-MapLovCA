import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:maplove/app.dart';
import 'package:maplove/config/commercial_catalog.dart';
import 'package:maplove/config/supabase_config.dart';
import 'package:maplove/services/native_billing_controller.dart';
import 'package:maplove/services/billing_presentation.dart';
import 'native_billing_controller_test.dart'
    show MockNativeStore, MemoryBillingStorage;

Widget localizedOffers(Widget child, String language) => MaterialApp(
  locale: Locale(language),
  supportedLocales: const [Locale('fr'), Locale('en')],
  localizationsDelegates: const [
    MapLovLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: child,
);

void main() {
  setUp(() => SupabaseConfig.forceUiOnlyForTesting = true);
  for (final tier in [
    CommercialTier.plus,
    CommercialTier.vip,
    CommercialTier.platinum,
  ]) {
    for (final mode in [
      CommercialRenewal.automatic,
      CommercialRenewal.prepaid,
    ]) {
      testWidgets(
        '${tier.name} ${mode.name}: grouped card preserves exact store offer',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final store = MockNativeStore();
          final billing = NativeBillingController(
            android: true,
            web: false,
            userId: () => 'fixture',
            googlePurchasesEnabled: true,
            gateway: store,
            storage: MemoryBillingStorage(),
            verify: (_) async => {},
            registerGoogleIdentity: () async => 'fixture',
            googleBasePlan: (_) async => null,
            canStartMembership: () async => true,
          );
          await billing.initialize();
          await tester.pumpWidget(
            localizedOffers(GooglePlayPlansScreen(controller: billing), 'fr'),
          );
          await tester.pumpAndSettle();
          final children =
              (tester.widget<ListView>(find.byType(ListView)).childrenDelegate
                      as SliverChildListDelegate)
                  .children;
          expect(children.whereType<PremiumMembershipCard>(), hasLength(3));
          expect(find.byType(SegmentedButton<CommercialRenewal>), findsNothing);
          expect(
            find.byKey(const Key('play_offer_plus-monthly')),
            findsNothing,
          );
          final cards = children.whereType<MapLovStoreOfferCard>().toList();
          expect(cards, hasLength(10));
          expect(cards.first.kind, BillingProductKind.boost);
          expect(cards[3].kind, BillingProductKind.superLikes);
          expect(
            children.indexWhere((w) => w is PremiumMembershipCard),
            greaterThan(
              children.lastIndexWhere((w) => w is MapLovStoreOfferCard),
            ),
          );
          final card = find.byKey(Key('play_membership_${tier.name}'));
          final model = children.whereType<PremiumMembershipCard>().singleWhere(
            (w) => w.tier == tier,
          );
          expect(model.monthlyPrice, contains('JPY'));
          expect(model.yearlyPrice, contains('JPY'));
          expect(model.saving, isNull);
          await tester.scrollUntilVisible(card, 250);
          final choose = find.descendant(
            of: card,
            matching: find.byType(FilledButton),
          );
          await tester.ensureVisible(choose);
          await tester.pumpAndSettle();
          await tester.tap(choose);
          await tester.pumpAndSettle();
          expect(
            find.byType(SegmentedButton<CommercialRenewal>),
            findsOneWidget,
          );
          if (mode == CommercialRenewal.prepaid) {
            await tester.tap(find.text('Prépayé').first);
            await tester.pumpAndSettle();
          }
          final id = mode == CommercialRenewal.automatic
              ? '${tier.name}-quarterly'
              : '${tier.name}-prepaid-3m';
          final choice = find.byKey(Key('play_offer_$id'));
          await tester.scrollUntilVisible(
            choice,
            150,
            scrollable: find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            ),
          );
          await tester.tap(choice);
          await tester.pump();
          expect(store.launched, isEmpty);
          await tester.tap(
            choice,
          ); // Same selected duration continues without scrolling.
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byKey(const Key('play_purchase_confirm')),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final purchase = store.launched.single as GooglePlayPurchaseParam;
          expect(purchase.offerToken, 'mock-offer-$id');
          expect(
            purchase.productDetails.id,
            tier == CommercialTier.platinum
                ? 'maplov_platinum'
                : 'maplov_premium_${tier.name}',
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          billing.dispose();
        },
      );
    }
  }
  for (final language in ['fr', 'en']) {
    testWidgets(
      'Platinum card uses configured allowances and translates $language',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          localizedOffers(
            Scaffold(
              body: SingleChildScrollView(
                child: PremiumMembershipCard(
                  tier: CommercialTier.platinum,
                  monthlyPrice: '29,99 CAD',
                  onSelected: () {},
                ),
              ),
            ),
            language,
          ),
        );
        await tester.pumpAndSettle();
        final allowance = CommercialAllowances.byTier[CommercialTier.platinum]!;
        expect(
          find.text(
            '${allowance.monthlySuperLikes} Super Likes ${language == 'fr' ? 'par mois' : 'per month'}',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            '${allowance.monthlyBoosts30m} Boosts ${language == 'fr' ? 'de 30 min par mois' : 'of 30 min per month'}',
          ),
          findsOneWidget,
        );
        expect(
          find.text(language == 'fr' ? 'Choisir Platinum' : 'Choose Platinum'),
          findsOneWidget,
        );
        expect(find.byType(SegmentedButton<CommercialRenewal>), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
