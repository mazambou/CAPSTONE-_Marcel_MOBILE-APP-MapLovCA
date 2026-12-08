part of '../../app.dart';

class PurchaseStatusScreen extends StatefulWidget {
  const PurchaseStatusScreen({
    super.key,
    this.planName = 'Premium Plus',
    this.controller,
    this.summaryLoader,
  });
  final String planName;
  final NativeBillingController? controller;
  final Future<BillingPurchaseSummary> Function(String, Map<String, dynamic>?)?
  summaryLoader;
  @override
  State<PurchaseStatusScreen> createState() => _PurchaseStatusScreenState();
}

class _PurchaseStatusScreenState extends State<PurchaseStatusScreen> {
  int _revision = -1;
  String? _productId;
  Future<BillingPurchaseSummary>? _summary;

  @override
  Widget build(BuildContext context) {
    final service = widget.controller ?? PurchaseService.instance;
    final french = Localizations.localeOf(context).languageCode == 'fr';
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final productId = service.lastVerifiedProductId;
        final verified = productId != null;
        final failed = service.error != null;
        if (verified &&
            (_revision != service.verificationRevision ||
                _productId != productId)) {
          _revision = service.verificationRevision;
          _productId = productId;
          _summary =
              (widget.summaryLoader ??
              MapLovRepository.instance.purchaseSummary)(
                productId,
                service.lastVerifiedResult,
              );
        }
        return _AppPage(
          title: french ? 'Confirmation d’achat' : 'Purchase confirmation',
          children: [
            if (verified)
              FutureBuilder<BillingPurchaseSummary>(
                future: _summary,
                builder: (context, snapshot) {
                  final summary =
                      snapshot.data ??
                      BillingPurchaseSummary(productId: productId);
                  return PurchaseConfirmationDetails(
                    summary: summary,
                    loading: snapshot.connectionState != ConnectionState.done,
                    loadFailed: snapshot.hasError,
                  );
                },
              )
            else ...[
              Icon(
                failed ? Icons.error_outline : Icons.hourglass_top,
                size: 96,
                color: failed ? AppColors.error : AppColors.coral,
              ),
              const SizedBox(height: 18),
              Text(
                service.purchasePending
                    ? (french
                          ? 'Paiement en attente dans Google Play.'
                          : 'Payment pending in Google Play.')
                    : failed
                    ? (french ? 'Achat non activé' : 'Purchase not activated')
                    : (french
                          ? 'Vérification de votre achat…'
                          : 'Verifying your purchase…'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                failed
                    ? context.tr(service.error!)
                    : (french
                          ? 'La transaction est vérifiée de manière sécurisée auprès de la boutique.'
                          : 'The transaction is being securely verified with the store.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.grayText),
              ),
            ],
            const SizedBox(height: 26),
            if (service.finalizationPending)
              Text(
                french
                    ? 'Vos avantages sont enregistrés. La confirmation de la boutique sera relancée automatiquement.'
                    : 'Your benefits are saved. Store confirmation will be retried automatically.',
              ),
            if (verified)
              _PrimaryButton(
                'Start exploring',
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.home,
                  (_) => false,
                ),
              )
            else if (failed)
              _PrimaryButton(
                'Back to plans',
                onPressed: () => Navigator.pop(context),
              )
            else
              const Center(child: Text('Waiting for the store confirmation…')),
          ],
        );
      },
    );
  }
}

class PurchaseConfirmationDetails extends StatelessWidget {
  const PurchaseConfirmationDetails({
    super.key,
    required this.summary,
    this.loading = false,
    this.loadFailed = false,
  });
  final BillingPurchaseSummary summary;
  final bool loading;
  final bool loadFailed;
  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final french = locale.languageCode == 'fr';
    final kind = summary.product.kind;
    return Column(
      children: [
        Icon(
          switch (kind) {
            BillingProductKind.superLikes => Icons.favorite_rounded,
            BillingProductKind.boost => Icons.rocket_launch_rounded,
            BillingProductKind.countryPass => Icons.travel_explore,
            BillingProductKind.internationalPass => Icons.public_rounded,
            BillingProductKind.subscription => Icons.workspace_premium,
            _ => Icons.check_circle_outline,
          },
          size: 88,
          color: AppColors.coral,
        ),
        const SizedBox(height: 18),
        Text(
          french ? 'Achat réussi !' : 'Purchase successful!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        Text(
          summary.headline(french),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(summary.message(french), textAlign: TextAlign.center),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(),
          ),
        if (summary.balance != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              french
                  ? 'Nouveau solde : ${summary.balance} Super Likes'
                  : 'New balance: ${summary.balance} Super Likes',
              key: const Key('purchase_current_balance'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        if (summary.durationSeconds != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${french ? 'Durée' : 'Duration'} : ${billingDuration(summary.durationSeconds!, french)}',
            ),
          ),
        if (summary.country != null)
          Text(
            '${french ? 'Pays de résidence' : 'Country of residence'} : ${summary.country}',
          ),
        if (summary.months != null)
          Text('${summary.months} ${french ? 'mois' : 'month(s)'}'),
        if (summary.autoRenew != null)
          Text(
            summary.autoRenew!
                ? (french ? 'Renouvellement automatique' : 'Automatic renewal')
                : (french
                      ? 'Prépayé · Sans renouvellement automatique'
                      : 'Prepaid · No automatic renewal'),
          ),
        if (summary.expiresAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${french ? 'Expire le' : 'Expires on'} ${formatBillingDate(summary.expiresAt, locale.toLanguageTag())}',
            ),
          ),
        if (loadFailed)
          Text(
            french
                ? 'Les détails du compte sont temporairement indisponibles.'
                : 'Account details are temporarily unavailable.',
          ),
      ],
    );
  }
}
