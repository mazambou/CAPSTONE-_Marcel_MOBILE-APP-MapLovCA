part of '../../app.dart';

class GooglePlayPlansScreen extends StatefulWidget {
  const GooglePlayPlansScreen({super.key});
  @override
  State<GooglePlayPlansScreen> createState() => _GooglePlayPlansScreenState();
}

class _GooglePlayPlansScreenState extends State<GooglePlayPlansScreen> {
  String? _selectedId;
  final _subscription = MapLovRepository.instance.subscriptionInfo();

  String _offerTitle(NativeStoreOffer item, bool fr) {
    final product = BillingProductPresentation(item.offer.playProductId);
    if (item.offer.tier != null) {
      final months = item.offer.months!;
      return '$months ${fr
          ? 'mois'
          : months == 1
          ? 'month'
          : 'months'}';
    }
    if (item.offer.quantity != null) {
      return '${item.offer.quantity} Super Likes';
    }
    return '${product.label(fr)} · ${billingDuration(item.offer.durationSeconds!, fr)}';
  }

  String _price(NativeStoreOffer offer) => NumberFormat.currency(
    locale: Localizations.localeOf(context).toLanguageTag(),
    name: offer.details.currencyCode,
  ).format(offer.details.rawPrice);

  Future<void> _purchase(NativeStoreOffer offer) async {
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          offer.offer.tier == null
              ? _offerTitle(offer, fr)
              : '${BillingProductPresentation(offer.offer.playProductId).label(fr)} · ${_offerTitle(offer, fr)}',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_price(offer)),
            Text(
              offer.offer.renewal == CommercialRenewal.automatic
                  ? (fr
                        ? 'Renouvellement automatique jusqu’à résiliation.'
                        : 'Renews automatically until cancelled.')
                  : offer.offer.renewal == CommercialRenewal.prepaid
                  ? (fr
                        ? 'Abonnement prépayé. Aucun renouvellement automatique.'
                        : 'Prepaid membership. No automatic renewal.')
                  : (fr
                        ? 'Achat ponctuel. Aucun renouvellement automatique.'
                        : 'One-time purchase. No automatic renewal.'),
            ),
            if (offer.offer.tier != null)
              Text(
                fr
                    ? 'Lors d’un changement de forfait, Google Play affiche le montant facturé et la valeur restante de l’ancien forfait. Une recharge prépayée prolonge votre abonnement.'
                    : 'For a plan change, Google Play shows the amount charged now and credits the remaining value of your previous plan. Prepaid top-ups extend your membership.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue with Google Play'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final launched = await PurchaseService.instance.buyGoogleOffer(offer);
    if (!mounted) return;
    if (launched) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PurchaseStatusScreen(planName: offer.details.title),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            PurchaseService.instance.error ?? 'The store is unavailable.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: PurchaseService.instance,
    builder: (context, _) {
      final fr = Localizations.localeOf(context).languageCode == 'fr';
      final billing = PurchaseService.instance;
      final offers = billing.googleOffers;
      return _AppPage(
        title: fr
            ? 'Abonnements et achats Google Play'
            : 'Google Play memberships and purchases',
        children: [
          FutureBuilder<SubscriptionInfo>(
            future: _subscription,
            builder: (context, snapshot) => Text(
              '${context.tr('Current plan')}: ${snapshot.data?.displayName ?? 'Free'}',
            ),
          ),
          Text(
            fr
                ? 'Les prix et les offres disponibles sont fournis par Google Play pour votre compte.'
                : 'Prices and available plans are provided by Google Play for your account.',
          ),
          if (!billing.googlePurchasesEnabled)
            Text(
              fr
                  ? 'Les achats Google Play ne sont pas activés.'
                  : 'Google Play purchases are not enabled.',
            ),
          if (billing.loading) const LinearProgressIndicator(),
          if (billing.error != null)
            Text(
              billing.error!,
              style: const TextStyle(color: AppColors.error),
            ),
          if (!billing.loading && offers.isEmpty)
            Text(
              fr
                  ? 'Aucune offre n’est actuellement disponible pour ce compte.'
                  : 'No store offers are available for this account yet.',
            ),
          for (final tier in [
            CommercialTier.plus,
            CommercialTier.vip,
            CommercialTier.platinum,
            null,
          ].where((tier) => offers.any((item) => item.offer.tier == tier))) ...[
            const SizedBox(height: 16),
            Text(
              switch (tier) {
                CommercialTier.plus => 'Plus',
                CommercialTier.vip => 'VIP',
                CommercialTier.platinum => 'Platinum',
                _ =>
                  fr
                      ? 'Boosts, Pass et Super Likes'
                      : 'Boosts, Passes and Super Likes',
              },
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            for (final offer in offers.where((item) => item.offer.tier == tier))
              MapLovStoreOfferCard(
                key: Key('play_offer_${offer.offer.id}'),
                selected: _selectedId == offer.offer.id,
                kind: BillingProductPresentation(
                  offer.offer.playProductId,
                ).kind,
                title:
                    'MapLov - ${offer.offer.tier == null ? _offerTitle(offer, fr) : '${BillingProductPresentation(offer.offer.playProductId).label(fr)} · ${_offerTitle(offer, fr)}'}',
                subtitle: switch (offer.offer.renewal) {
                  CommercialRenewal.automatic =>
                    fr ? 'Renouvellement automatique' : 'Automatic renewal',
                  CommercialRenewal.prepaid => fr ? 'Prépayé' : 'Prepaid',
                  CommercialRenewal.oneTime =>
                    fr ? 'Achat ponctuel' : 'One-time purchase',
                },
                price: _price(offer),
                onSelected: billing.purchasing
                    ? null
                    : () => setState(() => _selectedId = offer.offer.id),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed:
                !billing.googlePurchasesEnabled ||
                    billing.purchasing ||
                    _selectedId == null
                ? null
                : () {
                    final selected = offers
                        .where((item) => item.offer.id == _selectedId)
                        .firstOrNull;
                    if (selected != null) unawaited(_purchase(selected));
                  },
            child: const Text('Continue with Google Play'),
          ),
          TextButton(
            onPressed: billing.purchasing ? null : billing.restore,
            child: const Text('Restore purchases'),
          ),
          TextButton(
            onPressed: billing.openSubscriptionManagement,
            child: const Text('Manage subscription'),
          ),
        ],
      );
    },
  );
}

class MapLovStoreOfferCard extends StatelessWidget {
  const MapLovStoreOfferCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.kind,
    required this.selected,
    this.onSelected,
  });

  final String title;
  final String subtitle;
  final String price;
  final BillingProductKind kind;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 400;
      final icon = switch (kind) {
        BillingProductKind.superLikes => Icons.favorite_border_rounded,
        BillingProductKind.boost => Icons.rocket_launch_outlined,
        BillingProductKind.countryPass => Icons.travel_explore_rounded,
        BillingProductKind.internationalPass => Icons.public_rounded,
        BillingProductKind.subscription => Icons.workspace_premium_outlined,
        BillingProductKind.unknown => Icons.shopping_bag_outlined,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Semantics(
          button: true,
          selected: selected,
          enabled: onSelected != null,
          child: Material(
            color: selected ? const Color(0xFFFFEAF0) : AppColors.palePink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                color: selected ? AppColors.softPink : AppColors.blush,
                width: selected ? 1.8 : 1.2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onSelected,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        size: compact ? 22 : 26,
                        color: AppColors.deepPink,
                      ),
                    ),
                    SizedBox(width: compact ? 8 : 14),
                    Container(
                      width: compact ? 40 : 54,
                      height: compact ? 44 : 54,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.softPink, AppColors.deepPink],
                        ),
                        borderRadius: BorderRadius.circular(compact ? 13 : 17),
                      ),
                      child: Icon(
                        icon,
                        color: Colors.white,
                        size: compact ? 27 : 36,
                      ),
                    ),
                    SizedBox(width: compact ? 10 : 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: compact ? 15 : 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.darkText,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: compact ? 13 : 15,
                              color: AppColors.darkText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: compact ? 8 : 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: compact ? 100 : 160,
                      ),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 10 : 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.deepPink,
                          borderRadius: BorderRadius.circular(40),
                        ),
                        child: Text(
                          price,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? 14 : 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
