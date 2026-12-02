import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';

import '../config/commercial_catalog.dart';

abstract interface class NativeStoreGateway {
  Stream<List<PurchaseDetails>> get updates;
  Future<bool> available();
  Future<ProductDetailsResponse> query(Set<String> ids);
  Future<bool> buy(PurchaseParam params, {required bool consumable});
  Future<void> complete(PurchaseDetails purchase);
  Future<void> restore();
  Future<List<PurchaseDetails>> pastPurchases();
}

class PluginStoreGateway implements NativeStoreGateway {
  InAppPurchase get _store => InAppPurchase.instance;
  @override
  Stream<List<PurchaseDetails>> get updates => _store.purchaseStream;
  @override
  Future<bool> available() => _store.isAvailable();
  @override
  Future<ProductDetailsResponse> query(Set<String> ids) =>
      _store.queryProductDetails(ids);
  @override
  Future<bool> buy(PurchaseParam params, {required bool consumable}) =>
      consumable
      ? _store.buyConsumable(purchaseParam: params, autoConsume: false)
      : _store.buyNonConsumable(purchaseParam: params);
  @override
  Future<void> complete(PurchaseDetails purchase) =>
      _store.completePurchase(purchase);
  @override
  Future<void> restore() => _store.restorePurchases();
  @override
  Future<List<PurchaseDetails>> pastPurchases() async {
    final response = await _store
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
        .queryPastPurchases();
    if (response.error != null) throw StateError('STORE_HISTORY_UNAVAILABLE');
    return response.pastPurchases;
  }
}

abstract interface class PendingBillingStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class SecurePendingBillingStorage implements PendingBillingStorage {
  static const _key = 'maplov_pending_store_verifications_v1';
  final _storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
}

class NativeStoreOffer {
  const NativeStoreOffer({
    required this.offer,
    required this.details,
    this.offerToken,
    this.pricingPhases = const [],
  });
  final CommercialOffer offer;
  final ProductDetails details;
  final String? offerToken;
  final List<PricingPhaseWrapper> pricingPhases;
  String get price => details.price;

  static List<NativeStoreOffer> fromProducts(List<ProductDetails> products) {
    final result = <NativeStoreOffer>[];
    for (final product in products) {
      if (product is! GooglePlayProductDetails) continue;
      final index = product.subscriptionIndex;
      if (index == null &&
          (product.productDetails.oneTimePurchaseOfferDetailsList?.length ??
                  0) >
              1) {
        // This installed plugin does not expose purchase-option identifiers.
        // Never display one option's price and silently buy another option.
        continue;
      }
      final subscription = index == null
          ? null
          : product.productDetails.subscriptionOfferDetails?[index];
      // Do not silently select a promotional offer whose multiple price phases
      // would be misrepresented as a single base-plan price in this screen.
      if (subscription?.offerId != null) continue;
      final offer = CommercialCatalog.findPlayOffer(
        product.id,
        basePlanId: subscription?.basePlanId,
      );
      if (offer == null) continue;
      result.add(
        NativeStoreOffer(
          offer: offer,
          details: product,
          offerToken: product.offerToken,
          pricingPhases: subscription?.pricingPhases ?? const [],
        ),
      );
    }
    return List.unmodifiable(result);
  }
}

class NativeBillingController extends ChangeNotifier {
  NativeBillingController({
    required this.android,
    required this.web,
    required this.userId,
    required this.verify,
    required this.registerGoogleIdentity,
    required this.googleBasePlan,
    required this.canStartMembership,
    NativeStoreGateway? gateway,
    PendingBillingStorage? storage,
    this.googlePurchasesEnabled = false,
    this.googlePurchaseAccess,
    this.retryInterval = const Duration(seconds: 30),
  }) : gateway = gateway ?? PluginStoreGateway(),
       storage = storage ?? SecurePendingBillingStorage();

  final bool android;
  final bool web;
  final bool googlePurchasesEnabled;
  final Future<bool> Function()? googlePurchaseAccess;
  final String? Function() userId;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> receipt)
  verify;
  final Future<String> Function() registerGoogleIdentity;
  final Future<String?> Function(String tokenHash) googleBasePlan;
  final Future<bool> Function() canStartMembership;
  final NativeStoreGateway gateway;
  final PendingBillingStorage storage;
  final Duration retryInterval;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Timer? _retryTimer;
  bool _initialized = false;
  bool _disposed = false;
  bool _launching = false;
  bool _waiting = false;
  bool _retrying = false;
  bool _processing = false;
  Future<void> _work = Future.value();
  final Map<String, Map<String, dynamic>> _pending = {};
  final Map<String, PurchaseDetails> _appleCompletion = {};
  List<ProductDetails> products = const [];
  List<NativeStoreOffer> get googleOffers =>
      NativeStoreOffer.fromProducts(products);
  bool storeAvailable = false;
  bool loading = false;
  bool purchasePending = false;
  bool finalizationPending = false;
  String? error;
  String? lastVerifiedProductId;
  Map<String, dynamic>? lastVerifiedResult;
  int verificationRevision = 0;
  bool get purchasing => _launching || _waiting || _retrying || _processing;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _save() => storage.write(jsonEncode(_pending));

  Future<void> initialize() async {
    if (_initialized || web) return;
    _initialized = true;
    loading = true;
    _notify();
    try {
      final saved = await storage.read();
      if (saved != null) {
        final decoded = jsonDecode(saved) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          _pending[entry.key] = Map<String, dynamic>.from(entry.value as Map);
        }
      }
      _subscription = gateway.updates.listen(
        (updates) {
          _work = _work
              .then((_) async {
                _processing = true;
                try {
                  await _handle(updates);
                } finally {
                  _processing = false;
                  _notify();
                }
              })
              .catchError((Object _) {
                error = 'Store verification will be retried.';
                _notify();
              });
        },
        onError: (Object _) {
          error = 'The store is temporarily unavailable.';
          _notify();
        },
      );
      storeAvailable = await gateway.available();
      if (storeAvailable) {
        final ids = android
            ? CommercialCatalog.offers
                  .map((offer) => offer.playProductId)
                  .toSet()
            : <String>{'maplov_plus_monthly', 'maplov_elite_monthly'};
        final response = await gateway.query(ids);
        products = List.unmodifiable(response.productDetails);
        if (response.error != null) {
          error = 'The store catalogue is temporarily unavailable.';
        }
        // Missing/inactive products are not a global failure for other offers.
      }
      _retryTimer = Timer.periodic(
        retryInterval,
        (_) => unawaited(retryPending()),
      );
      await retryPending();
    } catch (_) {
      error = 'The store could not be initialized. Please retry.';
      _initialized = false;
    } finally {
      loading = false;
      _notify();
    }
  }

  ProductDetails? product(String id) =>
      products.where((item) => item.id == id).firstOrNull;

  Future<bool> buy(String productId) async {
    if (android) {
      final matches = googleOffers
          .where((item) => item.offer.id == productId)
          .toList();
      if (matches.length != 1) {
        error = 'Select a specific store plan.';
        _notify();
        return false;
      }
      return buyGoogleOffer(matches.single);
    }
    final selected = product(productId);
    if (selected == null || userId() == null || purchasing) return false;
    return _launch(
      PurchaseParam(productDetails: selected, applicationUserName: userId()),
      false,
    );
  }

  Future<bool> buyGoogleOffer(NativeStoreOffer selected) async {
    if (!android ||
        web ||
        !googlePurchasesEnabled ||
        purchasing ||
        userId() == null ||
        !googleOffers.contains(selected) &&
            !googleOffers.any(
              (offer) =>
                  identical(offer.details, selected.details) &&
                  offer.offer.id == selected.offer.id,
            )) {
      error = googlePurchasesEnabled
          ? 'This store offer is unavailable.'
          : 'Google Play purchases are not enabled.';
      _notify();
      return false;
    }
    _launching = true;
    _notify();
    try {
      if (googlePurchaseAccess != null && !await googlePurchaseAccess!()) {
        error = 'Google Play purchases are not authorized for this account.';
        return false;
      }
      if (selected.offer.tier != null && !await canStartMembership()) {
        error =
            'Manage your current subscription before starting another membership.';
        return false;
      }
      final account = await registerGoogleIdentity();
      ChangeSubscriptionParam? replacement;
      if (selected.offer.tier != null) {
        final previous = (await gateway.pastPurchases())
            .whereType<GooglePlayPurchaseDetails>()
            .where(
              (item) =>
                  item.status != PurchaseStatus.pending &&
                  const {
                    'maplov_premium_plus',
                    'maplov_premium_vip',
                    'maplov_platinum',
                    'maplov_plus_monthly',
                    'maplov_elite_monthly',
                    'maplov_vip_monthly',
                  }.contains(item.productID),
            )
            .toList();
        if (previous.length > 1) {
          error =
              'Manage your current subscription before starting another membership.';
          return false;
        }
        if (previous.isNotEmpty) {
          final old = previous.single;
          final tokenHash = sha256
              .convert(utf8.encode(old.verificationData.serverVerificationData))
              .toString();
          final oldPlan = await googleBasePlan(tokenHash);
          if (oldPlan == null &&
              const {
                'maplov_premium_plus',
                'maplov_premium_vip',
                'maplov_platinum',
              }.contains(old.productID)) {
            error = 'Restore purchases before changing this plan.';
            return false;
          }
          final topUp =
              old.productID == selected.details.id &&
              oldPlan?.contains('-prepaid-') == true &&
              selected.offer.renewal == CommercialRenewal.prepaid;
          if (!topUp) {
            replacement = ChangeSubscriptionParam(
              oldPurchaseDetails: old,
              replacementMode: ReplacementMode.chargeFullPrice,
            );
          }
        }
      }
      return await _launch(
        GooglePlayPurchaseParam(
          productDetails: selected.details,
          applicationUserName: account,
          offerToken: selected.offerToken,
          changeSubscriptionParam: replacement,
        ),
        selected.offer.tier == null,
      );
    } catch (_) {
      error = 'The purchase could not be started. Please retry.';
      return false;
    } finally {
      _launching = false;
      _notify();
    }
  }

  Future<bool> _launch(PurchaseParam param, bool consumable) async {
    _launching = true;
    error = null;
    lastVerifiedProductId = null;
    lastVerifiedResult = null;
    finalizationPending = false;
    purchasePending = false;
    _notify();
    try {
      _waiting = true;
      final launched = await gateway.buy(param, consumable: consumable);
      if (!launched) {
        _waiting = false;
        error = 'The store could not open this purchase.';
      }
      return launched;
    } catch (_) {
      _waiting = false;
      error = 'The purchase could not be started. Please retry.';
      return false;
    } finally {
      _launching = false;
      _notify();
    }
  }

  Future<void> _handle(List<PurchaseDetails> updates) async {
    for (final purchase in updates) {
      if (purchase.status == PurchaseStatus.pending) {
        lastVerifiedProductId = null;
        lastVerifiedResult = null;
        purchasePending = true;
        _waiting = true;
        _notify();
        continue;
      }
      _waiting = false;
      purchasePending = false;
      if (purchase.status == PurchaseStatus.error ||
          purchase.status == PurchaseStatus.canceled) {
        lastVerifiedProductId = null;
        lastVerifiedResult = null;
        error = purchase.status == PurchaseStatus.canceled
            ? 'Purchase cancelled.'
            : 'The store could not complete this purchase.';
        _notify();
        continue;
      }
      if (purchase.status != PurchaseStatus.purchased &&
          purchase.status != PurchaseStatus.restored) {
        continue;
      }
      final owner = userId();
      if (owner == null) {
        error = 'Sign in to verify your store purchase.';
        _notify();
        continue;
      }
      final receipt = <String, dynamic>{
        'owner': owner,
        'productId': purchase.productID,
        'purchaseId': purchase.purchaseID,
        'source': purchase.verificationData.source,
        'restored': purchase.status == PurchaseStatus.restored,
        'serverVerificationData':
            purchase.verificationData.serverVerificationData,
      };
      final key = sha256
          .convert(
            utf8.encode(
              '${receipt['source']}:${receipt['serverVerificationData']}:${purchase.purchaseID}',
            ),
          )
          .toString();
      _pending[key] = receipt;
      if (!android && purchase.pendingCompletePurchase) {
        _appleCompletion[key] = purchase;
      }
      try {
        await _save();
        await _verifyPending(key, receipt);
      } catch (_) {
        error = 'Store verification will be retried.';
      }
    }
    _notify();
  }

  Future<void> _verifyPending(String key, Map<String, dynamic> receipt) async {
    if (receipt['owner'] != userId()) return;
    final payload = Map<String, dynamic>.of(receipt)..remove('owner');
    final result = await verify(payload);
    if (result['verified'] != true || result['durable'] != true) {
      throw StateError('VERIFICATION_NOT_DURABLE');
    }
    if (receipt['owner'] != userId()) return;
    finalizationPending = result['finalizationPending'] == true;
    if (result['entitled'] == true) {
      lastVerifiedProductId = receipt['productId'] as String;
      lastVerifiedResult = Map<String, dynamic>.unmodifiable(result);
      verificationRevision++;
      error = null;
    } else {
      lastVerifiedProductId = null;
      lastVerifiedResult = null;
      error = 'This purchase does not currently grant benefits.';
    }
    // Google finalization belongs exclusively to the backend. In particular,
    // never auto-consume before the durable grant, even on a replay.
    if (!android && _appleCompletion[key] != null) {
      await gateway.complete(_appleCompletion[key]!);
      _appleCompletion.remove(key);
    }
    if (!finalizationPending && result['status'] != 'pending') {
      _pending.remove(key);
      await _save();
    }
  }

  Future<void> retryPending() async {
    if (_retrying || _disposed || userId() == null) return;
    _retrying = true;
    try {
      _work = _work.then((_) async {
        for (final entry in Map.of(_pending).entries) {
          try {
            await _verifyPending(entry.key, entry.value);
          } catch (_) {
            error = 'Store verification will be retried.';
          }
        }
      });
      await _work;
    } finally {
      _retrying = false;
      _notify();
    }
  }

  Future<void> restore() async {
    error = null;
    lastVerifiedProductId = null;
    lastVerifiedResult = null;
    try {
      await gateway.restore();
      await retryPending();
    } catch (_) {
      error = 'Purchases could not be restored. Please retry.';
      _notify();
    }
  }

  @visibleForTesting
  Future<void> get settled => _work;

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
