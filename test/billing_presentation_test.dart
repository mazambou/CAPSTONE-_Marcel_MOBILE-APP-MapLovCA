import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/app.dart';
import 'package:maplove/services/billing_presentation.dart';
import 'package:maplove/config/supabase_config.dart';
import 'package:maplove/services/native_billing_controller.dart';

Widget localized(Widget child, String language, {bool page = false}) =>
    MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('fr')],
      localizationsDelegates: const [
        MapLovLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: page ? child : Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  SupabaseConfig.forceUiOnlyForTesting = true;
  testWidgets(
    'purchase screen loads actual verified purchase data, not its old plan title',
    (tester) async {
      final controller = NativeBillingController(
        android: true,
        web: false,
        userId: () => null,
        verify: (_) async => {},
        registerGoogleIdentity: () async => '',
        googleBasePlan: (_) async => null,
        canStartMembership: () async => true,
      );
      controller.lastVerifiedProductId = 'super_likes_30';
      controller.lastVerifiedResult = {'purchaseId': 'verified-purchase'};
      controller.verificationRevision = 1;
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        localized(
          PurchaseStatusScreen(
            planName: 'Wrong old subscription title',
            controller: controller,
            summaryLoader: (product, result) async {
              expect(product, 'super_likes_30');
              expect(result?['purchaseId'], 'verified-purchase');
              return const BillingPurchaseSummary(
                productId: 'super_likes_30',
                grantedUnits: 60,
                balance: 79,
              );
            },
          ),
          'fr',
          page: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('+60 Super Likes'), findsOneWidget);
      expect(find.text('Nouveau solde : 79 Super Likes'), findsOneWidget);
      expect(find.textContaining('Wrong old subscription title'), findsNothing);
    },
  );
  testWidgets(
    'manual VIP management screen never offers automatic renewal cancellation',
    (tester) async {
      await tester.pumpWidget(
        localized(
          SubscriptionManagementScreen(
            subscriptionLoader: () async => SubscriptionInfo(
              tier: 'vip',
              baseTier: 'vip',
              provider: 'manual',
              autoRenewEnabled: true,
              renewsAt: DateTime.utc(2026, 12, 18),
              sourceMetadata: const {'purpose': 'temporary_feature_test'},
            ),
          ),
          'fr',
          page: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Origine : Attribution administrative'), findsOneWidget);
      await tester.scrollUntilVisible(find.byIcon(Icons.restore), 200);
      expect(find.byIcon(Icons.cancel_outlined), findsNothing);
    },
  );
  testWidgets('empty store hides unavailable membership categories', (
    tester,
  ) async {
    await tester.pumpWidget(
      localized(const GooglePlayPlansScreen(), 'fr', page: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plus'), findsNothing);
    expect(find.text('VIP'), findsNothing);
    expect(find.text('Platinum'), findsNothing);
    expect(
      find.text('Aucune offre n’est actuellement disponible pour ce compte.'),
      findsOneWidget,
    );
  });
  for (final provider in ['google', 'stripe', 'apple']) {
    testWidgets('paid $provider membership keeps its renewal management', (
      tester,
    ) async {
      await tester.pumpWidget(
        localized(
          SubscriptionManagementScreen(
            subscriptionLoader: () async => SubscriptionInfo(
              tier: 'vip',
              baseTier: 'vip',
              provider: provider,
              autoRenewEnabled: true,
              renewsAt: DateTime.utc(2026, 12, 18),
            ),
          ),
          'fr',
          page: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gérer'), findsOneWidget);
      expect(find.textContaining('Attribution administrative'), findsNothing);
      await tester.scrollUntilVisible(find.byIcon(Icons.cancel_outlined), 200);
      expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
    });
  }
  test(
    'manual VIP is an administrative grant, not a paid auto-renewing membership',
    () {
      final info = SubscriptionInfo(
        tier: 'vip',
        baseTier: 'vip',
        provider: 'manual',
        autoRenewEnabled: true,
        renewsAt: DateTime.utc(2026, 12, 18, 15, 53),
        sourceMetadata: const {'purpose': 'temporary_feature_test'},
      );
      expect(info.hasPaidSubscription, isFalse);
      expect(info.isVip, isTrue);
      expect(info.origin, SubscriptionOrigin.administrative);
      expect(info.renewsAt, DateTime.utc(2026, 12, 18, 15, 53));
    },
  );
  test(
    'verified promotional origin is separate from manual and paid rights',
    () {
      expect(
        subscriptionOrigin(
          provider: 'manual',
          tier: 'vip',
          metadata: {'purpose': 'founding_vip_first_1000'},
        ),
        SubscriptionOrigin.welcomeOffer,
      );
      expect(
        subscriptionOrigin(tier: 'free', promotional: true),
        SubscriptionOrigin.welcomeOffer,
      );
      expect(
        subscriptionOrigin(provider: 'google', tier: 'vip'),
        SubscriptionOrigin.paid,
      );
      expect(
        const SubscriptionInfo(
          tier: 'vip',
          baseTier: 'plus',
          provider: 'stripe',
          isPromotionalVip: true,
        ).hasPaidSubscription,
        isTrue,
      );
    },
  );
  test(
    'confirmation uses recorded units and current balance rather than catalogue constants',
    () {
      const summary = BillingPurchaseSummary(
        productId: 'super_likes_30',
        grantedUnits: 60,
        balance: 79,
      );
      expect(summary.headline(true), '+60 Super Likes');
      expect(summary.balance, 79);
      expect(
        const BillingPurchaseSummary(
          productId: 'super_likes_30',
        ).headline(true),
        'Super Likes',
      );
    },
  );
  for (final id in [
    'super_likes_30',
    'boost_30min',
    'country_pass_24h',
    'international_pass_7d',
    'maplov_premium_plus',
    'maplov_premium_vip',
    'maplov_platinum',
  ]) {
    test('product-specific presentation for $id', () {
      final product = BillingProductPresentation(id);
      expect(product.kind, isNot(BillingProductKind.unknown));
      expect(product.label(true), isNotEmpty);
      expect(product.label(false), isNotEmpty);
      if (!id.startsWith('maplov_')) {
        expect(
          BillingProductPresentation(id, tier: 'free').kind,
          isNot(BillingProductKind.subscription),
        );
      }
    });
  }
  test('only verified money is shown with the currency precision', () {
    expect(
      verifiedBillingAmount({
        'provider': 'google',
        'amount_minor': 999,
        'currency_code': 'CAD',
      }, 'en'),
      isNull,
    );
    expect(
      verifiedBillingAmount({
        'provider': 'google',
        'verified_total': {
          'currencyCode': 'CAD',
          'units': '9',
          'nanos': 990000000,
        },
      }, 'en'),
      contains('9.99'),
    );
    final yen = verifiedBillingAmount({
      'provider': 'apple',
      'amount_minor': 321,
      'currency_code': 'JPY',
    }, 'en')!;
    expect(yen, contains('321'));
    expect(yen, isNot(contains('3.21')));
    expect(
      verifiedBillingAmount({
        'amount_minor': 5000,
        'currency_code': 'XAF',
      }, 'fr'),
      isNot(contains('50,00')),
    );
  });
  for (final language in ['fr', 'en']) {
    testWidgets(
      'Super Likes confirmation has actual values and correct language $language',
      (tester) async {
        await tester.pumpWidget(
          localized(
            const PurchaseConfirmationDetails(
              summary: BillingPurchaseSummary(
                productId: 'super_likes_30',
                grantedUnits: 30,
                balance: 34,
              ),
            ),
            language,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('+30 Super Likes'), findsOneWidget);
        expect(
          find.text(
            language == 'fr'
                ? 'Nouveau solde : 34 Super Likes'
                : 'New balance: 34 Super Likes',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            language == 'fr' ? 'Achat réussi !' : 'Purchase successful!',
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        expect(find.textContaining('Welcome to'), findsNothing);
      },
    );
    testWidgets('Welcome offer has expiry and no renewal controls $language', (
      tester,
    ) async {
      await tester.pumpWidget(
        localized(
          SubscriptionSummaryCard(
            info: SubscriptionInfo(
              tier: 'vip',
              baseTier: 'vip',
              provider: 'manual',
              sourceMetadata: const {'purpose': 'founding_vip_first_1000'},
              autoRenewEnabled: true,
              renewsAt: DateTime.utc(2026, 12, 18),
            ),
            onManage: () {},
          ),
          language,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          language == 'fr' ? 'Offre de bienvenue' : 'Welcome offer',
        ),
        findsOneWidget,
      );
      expect(
        find.text(language == 'fr' ? 'Prix : Gratuit' : 'Price: Free'),
        findsOneWidget,
      );
      expect(
        find.textContaining(language == 'fr' ? 'Expire le' : 'Expires on'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          language == 'fr' ? 'Non applicable' : 'Not applicable',
        ),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
    });
    testWidgets(
      'Admin sandbox receipt is marked non-revenue and has provider evidence $language',
      (tester) async {
        await tester.pumpWidget(
          localized(
            const BillingTransactionCard(
              transaction: {
                'provider': 'google',
                'product_id': 'super_likes_30',
                'tier': 'free',
                'environment': 'sandbox',
                'status': 'active',
                'quantity': 1,
                'granted_units': 30,
                'order_id': 'GPA.mock',
                'refunded_quantity': 0,
                'acknowledgement_state': 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
                'consumption_state': 'CONSUMPTION_STATE_CONSUMED',
                'revenue_eligible': false,
                'verified_total': {
                  'currencyCode': 'CAD',
                  'units': '9',
                  'nanos': 990000000,
                },
              },
            ),
            language,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            language == 'fr' ? 'Achat de test' : 'Test purchase',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            language == 'fr'
                ? 'Hors chiffre d’affaires réel'
                : 'Excluded from real revenue',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('GPA.mock'), findsOneWidget);
        expect(
          find.textContaining(
            language == 'fr'
                ? 'Consommation : Vérifiée'
                : 'Consumption : Verified',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
