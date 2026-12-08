part of '../../app.dart';

class GooglePlayPlansScreen extends StatefulWidget {
  const GooglePlayPlansScreen({super.key, this.controller});
  final NativeBillingController? controller;
  @override
  State<GooglePlayPlansScreen> createState() => _GooglePlayPlansScreenState();
}

class _GooglePlayPlansScreenState extends State<GooglePlayPlansScreen> {
  String? _selectedId;
  bool _purchasePending = false;
  NativeBillingController get _billing =>
      widget.controller ?? PurchaseService.instance;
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
    final duration = item.offer.durationSeconds;
    if (duration == null) return item.details.title;
    return '${product.label(fr)} · ${billingDuration(duration, fr)}';
  }

  String _price(NativeStoreOffer offer) => NumberFormat.currency(
    locale: Localizations.localeOf(context).toLanguageTag(),
    name: offer.details.currencyCode,
  ).format(offer.details.rawPrice);

  Future<void> _purchase(NativeStoreOffer offer) async {
    if (_purchasePending ||
        _billing.purchasing ||
        !_billing.googlePurchasesEnabled) {
      return;
    }
    setState(() => _purchasePending = true);
    try {
      await _confirmPurchase(offer);
    } finally {
      if (mounted) setState(() => _purchasePending = false);
    }
  }

  Future<void> _confirmPurchase(NativeStoreOffer offer) async {
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final current = await _subscription;
    if (!mounted) return;
    final redundant = billingOfferNeedsWarning(current.tier, offer.offer.tier);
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
            if (redundant)
              Text(
                fr
                    ? 'Ce forfait est inférieur ou redondant avec vos droits actuels. Il peut ne pas apporter d’avantage supplémentaire.'
                    : 'This plan is lower than or overlaps your current benefits. It may add no additional benefits.',
                style: const TextStyle(color: AppColors.warning),
              ),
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
            child: Text(fr ? 'Annuler' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('play_purchase_confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              fr ? 'Continuer avec Google Play' : 'Continue with Google Play',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final launched = await _billing.buyGoogleOffer(offer);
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
        SnackBar(content: Text(_billing.error ?? 'The store is unavailable.')),
      );
    }
  }

  Widget _membershipCard(
    CommercialTier tier,
    List<NativeStoreOffer> offers,
    bool fr,
  ) {
    final variants = offers.where((o) => o.offer.tier == tier).toList();
    final primary =
        variants
            .where((o) => o.offer.renewal == CommercialRenewal.automatic)
            .firstOrNull ??
        variants.first;
    final sameMode = variants.where(
      (o) => o.offer.renewal == primary.offer.renewal,
    );
    final monthly = sameMode.where((o) => o.offer.months == 1).firstOrNull;
    final yearly = sameMode.where((o) => o.offer.months == 12).firstOrNull;
    String? saving;
    if (monthly != null &&
        yearly != null &&
        monthly.details.currencyCode == yearly.details.currencyCode) {
      final difference =
          monthly.details.rawPrice * 12 - yearly.details.rawPrice;
      if (difference > 0) {
        final amount = NumberFormat.currency(
          locale: Localizations.localeOf(context).toLanguageTag(),
          name: yearly.details.currencyCode,
        ).format(difference);
        saving =
            '${fr ? 'Économisez' : 'Save'} $amount (${(difference / (monthly.details.rawPrice * 12) * 100).floor()} %)';
      }
    }
    return PremiumMembershipCard(
      key: Key('play_membership_${tier.name}'),
      tier: tier,
      monthlyPrice: monthly == null ? null : _price(monthly),
      yearlyPrice: yearly == null ? null : _price(yearly),
      fallbackPrice: monthly == null && yearly == null
          ? '${_price(primary)} · ${_offerTitle(primary, fr)}'
          : null,
      saving: saving,
      onSelected: _billing.purchasing || _purchasePending
          ? null
          : () => unawaited(_configureMembership(tier)),
    );
  }

  Future<void> _configureMembership(CommercialTier tier) async {
    // Keep the store offer itself: never reconstruct a token from a tier or price.
    final variants = _billing.googleOffers
        .where((o) => o.offer.tier == tier)
        .toList();
    if (variants.isEmpty) return;
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final modes = [
      CommercialRenewal.automatic,
      CommercialRenewal.prepaid,
    ].where((mode) => variants.any((o) => o.offer.renewal == mode)).toList();
    var mode = modes.first;
    NativeStoreOffer? selected;
    final result = await showModalBottomSheet<NativeStoreOffer>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) {
          final choices =
              variants.where((o) => o.offer.renewal == mode).toList()
                ..sort((a, b) => a.offer.months!.compareTo(b.offer.months!));
          return FractionallySizedBox(
            heightFactor: 0.85,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ListView(
                children: [
                  Text(
                    tier == CommercialTier.plus
                        ? 'Plus'
                        : tier == CommercialTier.vip
                        ? 'VIP'
                        : 'Platinum',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<CommercialRenewal>(
                    segments: [
                      for (final value in modes)
                        ButtonSegment(
                          value: value,
                          label: Text(
                            value == CommercialRenewal.automatic
                                ? (fr
                                      ? 'Renouvellement automatique'
                                      : 'Automatic renewal')
                                : (fr ? 'Prépayé' : 'Prepaid'),
                          ),
                        ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (values) => update(() {
                      mode = values.single;
                      selected = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  for (final offer in choices)
                    MapLovStoreOfferCard(
                      key: Key('play_offer_${offer.offer.id}'),
                      title: _offerTitle(offer, fr),
                      subtitle: mode == CommercialRenewal.automatic
                          ? (fr
                                ? 'Renouvellement automatique'
                                : 'Automatic renewal')
                          : (fr ? 'Prépayé' : 'Prepaid'),
                      price: _price(offer),
                      kind: BillingProductKind.subscription,
                      selected: selected?.offer.id == offer.offer.id,
                      onSelected: () {
                        if (selected?.offer.id == offer.offer.id &&
                            _billing.googlePurchasesEnabled &&
                            !_billing.purchasing) {
                          Navigator.pop(sheetContext, offer);
                        } else {
                          update(() => selected = offer);
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('play_configure_continue'),
                    onPressed:
                        selected == null ||
                            !_billing.googlePurchasesEnabled ||
                            _billing.purchasing
                        ? null
                        : () => Navigator.pop(sheetContext, selected),
                    child: Text(
                      fr
                          ? 'Continuer avec Google Play'
                          : 'Continue with Google Play',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result != null && mounted) await _purchase(result);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _billing,
    builder: (context, _) {
      final fr = Localizations.localeOf(context).languageCode == 'fr';
      final billing = _billing;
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
          for (final kind in [
            BillingProductKind.boost,
            BillingProductKind.superLikes,
            BillingProductKind.countryPass,
            BillingProductKind.internationalPass,
            BillingProductKind.unknown,
          ])
            for (final offer in offers.where(
              (o) =>
                  o.offer.tier == null &&
                  BillingProductPresentation(o.offer.playProductId).kind ==
                      kind,
            ))
              MapLovStoreOfferCard(
                key: Key('play_offer_${offer.offer.id}'),
                selected: _selectedId == offer.offer.id,
                kind: kind,
                title: _offerTitle(offer, fr),
                subtitle: fr ? 'Achat ponctuel' : 'One-time purchase',
                price: _price(offer),
                onSelected: billing.purchasing || _purchasePending
                    ? null
                    : () {
                        if (_selectedId == offer.offer.id) {
                          unawaited(_purchase(offer));
                        } else {
                          setState(() => _selectedId = offer.offer.id);
                        }
                      },
              ),
          if (offers.any((o) => o.offer.tier != null)) ...[
            const SizedBox(height: 24),
            Text(
              fr ? 'Abonnements' : 'Memberships',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            for (final tier in CommercialTier.values.where(
              (t) => t != CommercialTier.free,
            ))
              if (offers.any((o) => o.offer.tier == tier))
                _membershipCard(tier, offers, fr),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed:
                !billing.googlePurchasesEnabled ||
                    billing.purchasing ||
                    _purchasePending ||
                    _selectedId == null
                ? null
                : () {
                    final selected = offers
                        .where((item) => item.offer.id == _selectedId)
                        .firstOrNull;
                    if (selected != null) unawaited(_purchase(selected));
                  },
            child: Text(
              fr ? 'Continuer avec Google Play' : 'Continue with Google Play',
            ),
          ),
          TextButton(
            onPressed: billing.purchasing ? null : billing.restore,
            child: Text(fr ? 'Restaurer les achats' : 'Restore purchases'),
          ),
          TextButton(
            onPressed: PurchaseService.instance.openSubscriptionManagement,
            child: Text(fr ? 'Gérer l’abonnement' : 'Manage subscription'),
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
    this.details,
  });

  final String title;
  final String subtitle;
  final String price;
  final BillingProductKind kind;
  final bool selected;
  final VoidCallback? onSelected;
  final Widget? details;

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
                          if (details != null) ...[
                            const SizedBox(height: 6),
                            details!,
                          ],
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
