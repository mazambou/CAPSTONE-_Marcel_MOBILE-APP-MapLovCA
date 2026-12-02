import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:maplove/config/commercial_catalog.dart';
import 'package:maplove/services/native_billing_controller.dart';

class MemoryBillingStorage implements PendingBillingStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async => value = data;
}

List<ProductDetails> storeProducts() {
  final result = <ProductDetails>[];
  for (final productId
      in CommercialCatalog.offers.map((offer) => offer.playProductId).toSet()) {
    final offers = CommercialCatalog.offers
        .where((offer) => offer.playProductId == productId)
        .toList();
    final subscription = offers.first.tier != null;
    result.addAll(
      GooglePlayProductDetails.fromProductDetails(
        ProductDetailsWrapper(
          description: 'Mock catalogue',
          name: productId,
          title: productId,
          productId: productId,
          productType: subscription ? ProductType.subs : ProductType.inapp,
          oneTimePurchaseOfferDetails: subscription
              ? null
              : const OneTimePurchaseOfferDetailsWrapper(
                  formattedPrice: '¥321',
                  priceAmountMicros: 321000000,
                  priceCurrencyCode: 'JPY',
                ),
          subscriptionOfferDetails: !subscription
              ? null
              : [
                  for (final offer in offers)
                    SubscriptionOfferDetailsWrapper(
                      basePlanId: offer.playBasePlanId!,
                      offerTags: const [],
                      offerIdToken: 'mock-offer-${offer.id}',
                      pricingPhases: [
                        PricingPhaseWrapper(
                          billingCycleCount: 0,
                          billingPeriod: 'P${offer.months}M',
                          formattedPrice: '¥${offer.months! * 321}',
                          priceAmountMicros: offer.months! * 321000000,
                          priceCurrencyCode: 'JPY',
                          recurrenceMode:
                              offer.renewal == CommercialRenewal.prepaid
                              ? RecurrenceMode.nonRecurring
                              : RecurrenceMode.infiniteRecurring,
                        ),
                      ],
                    ),
                ],
        ),
      ),
    );
  }
  return result;
}

class MockNativeStore implements NativeStoreGateway {
  final controller = StreamController<List<PurchaseDetails>>.broadcast(
    sync: true,
  );
  final List<PurchaseParam> launched = [];
  final List<bool> consumables = [];
  final List<PurchaseDetails> completed = [];
  Set<String>? queried;
  @override
  Stream<List<PurchaseDetails>> get updates => controller.stream;
  @override
  Future<bool> available() async => true;
  @override
  Future<ProductDetailsResponse> query(Set<String> ids) async {
    queried = ids;
    return ProductDetailsResponse(
      productDetails: storeProducts(),
      notFoundIDs: const [],
    );
  }

  @override
  Future<bool> buy(PurchaseParam params, {required bool consumable}) async {
    launched.add(params);
    consumables.add(consumable);
    return true;
  }

  @override
  Future<void> complete(PurchaseDetails purchase) async =>
      completed.add(purchase);
  @override
  Future<void> restore() async {}
  @override
  Future<List<PurchaseDetails>> pastPurchases() async => [];
}

PurchaseDetails purchase({
  String product = 'super_likes_5',
  String token = 'mock-token',
  String source = 'google_play',
  PurchaseStatus status = PurchaseStatus.purchased,
}) => PurchaseDetails(
  productID: product,
  purchaseID: 'order-$token',
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: token,
    source: source,
  ),
  transactionDate: '0',
  status: status,
)..pendingCompletePurchase = true;

void main() {
  test(
    'installed Android plugin accepts a single legacy-compatible one-time option and rejects ambiguous offers',
    () {
      const option = OneTimePurchaseOfferDetailsWrapper(
        formattedPrice: '¥321',
        priceAmountMicros: 321000000,
        priceCurrencyCode: 'JPY',
      );
      List<ProductDetails> buildOptions(int count) =>
          GooglePlayProductDetails.fromProductDetails(
            ProductDetailsWrapper(
              description: 'Mock',
              name: 'Super Likes',
              title: 'Super Likes',
              productId: 'super_likes_5',
              productType: ProductType.inapp,
              oneTimePurchaseOfferDetails: option,
              oneTimePurchaseOfferDetailsList: List.filled(count, option),
            ),
          );
      final single = NativeStoreOffer.fromProducts(buildOptions(1));
      expect(single.single.price, '¥321');
      expect(single.single.offer.playPurchaseOptionId, 'super-likes-5');
      expect(single.single.offerToken, isNull);
      expect(NativeStoreOffer.fromProducts(buildOptions(2)), isEmpty);
    },
  );
  NativeBillingController controller(
    MockNativeStore gateway,
    MemoryBillingStorage storage, {
    bool enabled = true,
    bool android = true,
    Future<bool> Function()? purchaseAccess,
    String? Function()? owner,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>)? verifier,
  }) => NativeBillingController(
    android: android,
    web: false,
    userId: owner ?? () => 'mock-user',
    googlePurchasesEnabled: enabled,
    googlePurchaseAccess: purchaseAccess,
    gateway: gateway,
    storage: storage,
    registerGoogleIdentity: () async => 'mock-account-hash',
    googleBasePlan: (_) async => null,
    canStartMembership: () async => true,
    verify:
        verifier ??
        (_) async => {
          'verified': true,
          'durable': true,
          'entitled': true,
          'status': 'active',
          'finalizationPending': false,
        },
  );

  Future<void> deliver(
    MockNativeStore gateway,
    NativeBillingController billing,
    List<PurchaseDetails> events,
  ) async {
    gateway.controller.add(events);
    await billing.settled;
  }

  test(
    'a server refusal blocks Google launch even when the client purchase flag is enabled',
    () async {
      final gateway = MockNativeStore();
      final billing = controller(
        gateway,
        MemoryBillingStorage(),
        purchaseAccess: () async => false,
      );
      addTearDown(billing.dispose);
      await billing.initialize();
      expect(await billing.buyGoogleOffer(billing.googleOffers.first), false);
      expect(gateway.launched, isEmpty);
      expect(billing.error, contains('not authorized'));
      expect(billing.purchasing, false);
    },
  );

  test(
    'all 24 base plans and 10 extras retain the Play price and offer token',
    () async {
      final gateway = MockNativeStore();
      final billing = controller(gateway, MemoryBillingStorage());
      addTearDown(billing.dispose);
      await billing.initialize();
      expect(gateway.queried, hasLength(13));
      expect(billing.googleOffers, hasLength(34));
      for (final offer in billing.googleOffers) {
        expect(offer.price, startsWith('¥'));
        expect(offer.details.currencyCode, 'JPY');
        if (offer.offer.tier != null) {
          expect(offer.offerToken, 'mock-offer-${offer.offer.id}');
        }
      }
      final quarterly = billing.googleOffers.firstWhere(
        (offer) => offer.offer.id == 'vip-quarterly',
      );
      expect(await billing.buyGoogleOffer(quarterly), isTrue);
      final param = gateway.launched.single as GooglePlayPurchaseParam;
      expect(param.productDetails.id, 'maplov_premium_vip');
      expect(param.offerToken, 'mock-offer-vip-quarterly');
      expect(param.applicationUserName, 'mock-account-hash');
    },
  );

  test(
    'new Google purchases are disabled by default and double clicks do not launch twice',
    () async {
      final gateway = MockNativeStore();
      final disabled = controller(
        gateway,
        MemoryBillingStorage(),
        enabled: false,
      );
      addTearDown(disabled.dispose);
      await disabled.initialize();
      expect(
        await disabled.buyGoogleOffer(disabled.googleOffers.first),
        isFalse,
      );
      expect(gateway.launched, isEmpty);
      final other = MockNativeStore();
      final billing = controller(other, MemoryBillingStorage());
      addTearDown(billing.dispose);
      await billing.initialize();
      final offer = billing.googleOffers.first;
      final first = billing.buyGoogleOffer(offer);
      final second = billing.buyGoogleOffer(offer);
      expect(await first, isTrue);
      expect(await second, isFalse);
      expect(other.launched, hasLength(1));
    },
  );

  test(
    'consumables launch without auto-consumption and Android never completes locally',
    () async {
      final gateway = MockNativeStore();
      final storage = MemoryBillingStorage();
      final billing = controller(gateway, storage);
      addTearDown(billing.dispose);
      await billing.initialize();
      final offer = billing.googleOffers.firstWhere(
        (offer) => offer.offer.id == 'super_likes_5',
      );
      await billing.buyGoogleOffer(offer);
      expect(gateway.consumables.single, isTrue);
      await deliver(gateway, billing, [purchase()]);
      expect(billing.lastVerifiedProductId, 'super_likes_5');
      expect(billing.lastVerifiedResult?['entitled'], isTrue);
      expect(
        () => billing.lastVerifiedResult!['entitled'] = false,
        throwsUnsupportedError,
      );
      expect(gateway.completed, isEmpty);
      expect(storage.value, '{}');
      await billing.buyGoogleOffer(offer);
      expect(billing.lastVerifiedResult, isNull);
    },
  );

  test(
    'pending, cancelled and refused purchases do not activate benefits',
    () async {
      var verified = 0;
      final gateway = MockNativeStore();
      final billing = controller(
        gateway,
        MemoryBillingStorage(),
        verifier: (_) async {
          verified++;
          return {};
        },
      );
      addTearDown(billing.dispose);
      await billing.initialize();
      await deliver(gateway, billing, [
        purchase(status: PurchaseStatus.pending),
      ]);
      expect(billing.purchasePending, isTrue);
      expect(verified, 0);
      await deliver(gateway, billing, [
        purchase(status: PurchaseStatus.canceled),
        purchase(status: PurchaseStatus.error),
      ]);
      expect(billing.lastVerifiedProductId, isNull);
      expect(verified, 0);
      expect(gateway.completed, isEmpty);
    },
  );

  test(
    'a successful HTTP response without a durable grant never activates benefits',
    () async {
      final gateway = MockNativeStore();
      final storage = MemoryBillingStorage();
      final billing = controller(
        gateway,
        storage,
        verifier: (_) async => {'verified': true},
      );
      addTearDown(billing.dispose);
      await billing.initialize();
      await deliver(gateway, billing, [purchase()]);
      expect(billing.lastVerifiedProductId, isNull);
      expect(gateway.completed, isEmpty);
      expect(storage.value, isNot('{}'));
    },
  );

  test(
    'network interruption survives controller restart and respects the original account',
    () async {
      final storage = MemoryBillingStorage();
      final gateway = MockNativeStore();
      final failing = controller(
        gateway,
        storage,
        verifier: (_) async => throw StateError('offline'),
      );
      await failing.initialize();
      await deliver(gateway, failing, [purchase()]);
      failing.dispose();
      expect(storage.value, contains('mock-token')); // Secure storage only.
      var checks = 0;
      String user = 'other-user';
      final restarted = controller(
        MockNativeStore(),
        storage,
        owner: () => user,
        verifier: (_) async {
          checks++;
          return {
            'verified': true,
            'durable': true,
            'entitled': true,
            'status': 'active',
          };
        },
      );
      addTearDown(restarted.dispose);
      await restarted.initialize();
      expect(checks, 0);
      user = 'mock-user';
      await restarted.retryPending();
      expect(checks, 1);
      expect(restarted.lastVerifiedProductId, 'super_likes_5');
      expect(storage.value, '{}');
    },
  );

  test(
    'a finalization failure retains the receipt for retry after the durable grant',
    () async {
      final storage = MemoryBillingStorage();
      final gateway = MockNativeStore();
      var retry = true;
      final billing = controller(
        gateway,
        storage,
        verifier: (_) async => {
          'verified': true,
          'durable': true,
          'entitled': true,
          'status': 'active',
          'finalizationPending': retry,
        },
      );
      addTearDown(billing.dispose);
      await billing.initialize();
      await deliver(gateway, billing, [purchase()]);
      expect(billing.finalizationPending, isTrue);
      expect(billing.lastVerifiedProductId, 'super_likes_5');
      expect(storage.value, isNot('{}'));
      retry = false;
      await billing.retryPending();
      expect(storage.value, '{}');
      expect(gateway.completed, isEmpty);
    },
  );

  test(
    'Apple is completed only after a durable provider verification',
    () async {
      final gateway = MockNativeStore();
      var fails = true;
      final billing = controller(
        gateway,
        MemoryBillingStorage(),
        android: false,
        verifier: (_) async {
          if (fails) throw StateError('offline');
          return {
            'verified': true,
            'durable': true,
            'entitled': true,
            'status': 'active',
          };
        },
      );
      addTearDown(billing.dispose);
      await billing.initialize();
      await deliver(gateway, billing, [
        purchase(product: 'maplov_plus_monthly', source: 'app_store'),
      ]);
      expect(gateway.completed, isEmpty);
      fails = false;
      await billing.retryPending();
      expect(gateway.completed, hasLength(1));
    },
  );

  test('two purchases of the same pack refresh account data twice', () async {
    final gateway = MockNativeStore();
    final billing = controller(gateway, MemoryBillingStorage());
    addTearDown(billing.dispose);
    await billing.initialize();
    await deliver(gateway, billing, [
      purchase(token: 'first'),
      purchase(token: 'second'),
    ]);
    expect(billing.verificationRevision, 2);
    expect(billing.lastVerifiedProductId, 'super_likes_5');
  });
}
