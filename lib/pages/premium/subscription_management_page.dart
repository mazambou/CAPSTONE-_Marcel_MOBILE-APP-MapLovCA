part of '../../app.dart';

class SubscriptionManagementScreen extends StatefulWidget {
  const SubscriptionManagementScreen({super.key, this.subscriptionLoader});
  final Future<SubscriptionInfo> Function()? subscriptionLoader;

  @override
  State<SubscriptionManagementScreen> createState() =>
      _SubscriptionManagementScreenState();
}

class _SubscriptionManagementScreenState
    extends State<SubscriptionManagementScreen> {
  late Future<SubscriptionInfo> subscription;
  late Future<List<Map<String, dynamic>>> purchases;
  late Future<List<Map<String, dynamic>>> entitlements;
  late Future<int> superLikes;

  @override
  void initState() {
    super.initState();
    _reload();
    PurchaseService.instance.addListener(_purchaseUpdated);
  }

  int _lastVerifiedRevision = 0;

  void _reload() {
    subscription =
        widget.subscriptionLoader?.call() ??
        MapLovRepository.instance.subscriptionInfo();
    purchases = MapLovRepository.instance.oneTimePurchases();
    entitlements = MapLovRepository.instance.activePaymentEntitlements();
    superLikes = MapLovRepository.instance.superLikesBalance();
  }

  void _purchaseUpdated() {
    final verified = PurchaseService.instance.lastVerifiedProductId;
    final revision = PurchaseService.instance.verificationRevision;
    if (!mounted || verified == null || revision == _lastVerifiedRevision) {
      return;
    }
    _lastVerifiedRevision = revision;
    setState(_reload);
  }

  ExternalPaymentProvider? _externalProvider(String? value) {
    for (final provider in ExternalPaymentProvider.values) {
      if (provider.apiName == value) return provider;
    }
    return null;
  }

  Future<void> _manageExternalSubscription(
    ExternalPaymentProvider provider,
  ) async {
    if (!AppConfig.externalCheckoutEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gérez cet abonnement sur la version Web sécurisée de MapLov.',
          ),
        ),
      );
      return;
    }

    if (provider == ExternalPaymentProvider.flutterwave) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Annuler le renouvellement ?'),
          content: const Text(
            'Flutterwave ne prélèvera plus les prochains mois. Vos avantages '
            'restent actifs jusqu’à la fin de la période déjà payée.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Conserver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirmer l’annulation'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final cancelled = await ExternalCheckoutService.instance
          .cancelFlutterwaveSubscription();
      if (!mounted) return;
      if (cancelled) {
        setState(_reload);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Renouvellement annulé.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ExternalCheckoutService.instance.error ??
                  'Impossible d’annuler le renouvellement.',
            ),
          ),
        );
      }
      return;
    }

    final opened = await ExternalCheckoutService.instance
        .openSubscriptionManagement(provider);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ExternalCheckoutService.instance.error ??
                'Impossible d’ouvrir la gestion de l’abonnement.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    PurchaseService.instance.removeListener(_purchaseUpdated);
    super.dispose();
  }

  Future<void> _manageCurrent(SubscriptionInfo info) async {
    final provider = _externalProvider(info.provider);
    if (provider != null) {
      await _manageExternalSubscription(provider);
      return;
    }
    await PurchaseService.instance.openSubscriptionManagement();
  }

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Mon abonnement et mes achats',
    children: [
      const _PlatinumBenefitsCard(),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final info = snapshot.data ?? const SubscriptionInfo();
          return SubscriptionSummaryCard(
            info: info,
            onManage: () => _manageCurrent(info),
          );
        },
      ),
      const _SectionTitle('Mes achats'),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: entitlements,
        builder: (context, snapshot) {
          final active = snapshot.data ?? const [];
          return Column(
            children: [
              for (final item in active)
                Card(
                  child: ListTile(
                    leading: Icon(
                      item['entitlement_kind'] == 'boost'
                          ? Icons.rocket_launch_rounded
                          : Icons.public_rounded,
                      color: AppColors.coral,
                    ),
                    title: Text(
                      BillingProductPresentation(
                        item['product_id']?.toString() ?? '',
                      ).offerLabel(
                        Localizations.localeOf(context).languageCode == 'fr',
                      ),
                    ),
                    subtitle: BillingCountdown(
                      expiresAt: parseBillingDate(item['expires_at'])!,
                      startsAt: parseBillingDate(item['starts_at']),
                    ),
                  ),
                ),
              FutureBuilder<int>(
                future: superLikes,
                builder: (context, balanceSnapshot) => Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.favorite_rounded,
                      color: AppColors.coral,
                    ),
                    title: const Text('Super Likes'),
                    subtitle: Text(
                      Localizations.localeOf(context).languageCode == 'fr'
                          ? '${balanceSnapshot.data ?? 0} restant${(balanceSnapshot.data ?? 0) == 1 ? '' : 's'}'
                          : '${balanceSnapshot.data ?? 0} remaining',
                    ),
                  ),
                ),
              ),
              if (active.isEmpty &&
                  snapshot.connectionState == ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Aucun Pass ou Boost actif.',
                    style: TextStyle(color: AppColors.grayText),
                  ),
                ),
            ],
          );
        },
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: purchases,
        builder: (context, snapshot) {
          final history = snapshot.data ?? const [];
          if (history.isEmpty) return const SizedBox.shrink();
          return ExpansionTile(
            leading: const Icon(Icons.shopping_bag_outlined),
            title: const Text('Historique des achats ponctuels'),
            children: [
              for (final item in history)
                ListTile(
                  title: Text(
                    BillingProductPresentation(
                      item['product_id']?.toString() ?? '',
                    ).offerLabel(
                      Localizations.localeOf(context).languageCode == 'fr',
                    ),
                  ),
                  subtitle: Text(_purchaseDate(item['created_at'])),
                ),
            ],
          );
        },
      ),
      const _SectionTitle('Actions'),
      ListTile(
        leading: const Icon(Icons.upgrade, color: AppColors.coral),
        title: const Text('Découvrir les offres Premium'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pushNamed(context, AppRoutes.premium),
      ),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final info = snapshot.data;
          if (info == null ||
              !info.hasPaidSubscription ||
              !info.autoRenewEnabled) {
            return const SizedBox.shrink();
          }
          final provider = _externalProvider(snapshot.data?.provider);
          return ListTile(
            leading: const Icon(Icons.cancel_outlined),
            title: const Text('Cancel automatic renewal'),
            subtitle: Text(
              provider == null
                  ? Localizations.localeOf(context).languageCode == 'fr'
                        ? 'Ouvrez les paramètres d’abonnement de votre boutique. Vos avantages restent actifs jusqu’à la fin de la période payée.'
                        : 'Open your store subscription settings. Benefits remain active until the paid period ends.'
                  : Localizations.localeOf(context).languageCode == 'fr'
                  ? 'Gérez cet abonnement avec ${provider.label}. Vos avantages restent actifs jusqu’à la fin de la période payée.'
                  : 'Manage this subscription with ${provider.label}. Benefits remain active until the paid period ends.',
            ),
            onTap: provider == null
                ? () async {
                    final opened = await PurchaseService.instance
                        .openSubscriptionManagement();
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Unable to open the store subscription settings.',
                          ),
                        ),
                      );
                    }
                  }
                : () => _manageExternalSubscription(provider),
          );
        },
      ),
      ListTile(
        leading: const Icon(Icons.restore),
        title: const Text('Restore purchases'),
        subtitle: const Text(
          'Restore a subscription purchased on this store account.',
        ),
        onTap: () async {
          await PurchaseService.instance.restore();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Restore request sent to the store.'),
              ),
            );
          }
        },
      ),
      FutureBuilder<SubscriptionInfo>(
        future: subscription,
        builder: (context, snapshot) {
          final history = snapshot.data?.history ?? const [];
          return ExpansionTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Billing history'),
            children: history.isEmpty
                ? const [ListTile(title: Text('No payment transactions yet.'))]
                : history
                      .map(
                        (item) => ListTile(
                          title: Text(
                            '${BillingProductPresentation(item['product_id']?.toString() ?? '', tier: item['tier']?.toString()).offerLabel(Localizations.localeOf(context).languageCode == 'fr')} • ${billingStatus(item['status']?.toString(), Localizations.localeOf(context).languageCode == 'fr')}',
                          ),
                          subtitle: Text(
                            '${billingProvider(item['provider']?.toString(), Localizations.localeOf(context).languageCode == 'fr')} • ${_purchaseDate(item['created_at'])}',
                          ),
                        ),
                      )
                      .toList(),
          );
        },
      ),
    ],
  );

  String _purchaseDate(dynamic value) =>
      formatBillingDate(value, Localizations.localeOf(context).toLanguageTag());
}

class SubscriptionSummaryCard extends StatelessWidget {
  const SubscriptionSummaryCard({super.key, required this.info, this.onManage});
  final SubscriptionInfo info;
  final VoidCallback? onManage;
  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final fr = locale.languageCode == 'fr';
    final welcome = info.origin == SubscriptionOrigin.welcomeOffer;
    final administrative = info.origin == SubscriptionOrigin.administrative;
    final canRenew = info.hasPaidSubscription;
    final expiry = info.renewsAt == null
        ? null
        : formatBillingDate(info.renewsAt, locale.toLanguageTag());
    return Card(
      color: AppColors.palePink,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fr ? 'Mon abonnement' : 'My membership',
              style: const TextStyle(color: AppColors.grayText),
            ),
            const SizedBox(height: 6),
            Text(
              'MapLov ${context.tr(info.displayName)}${welcome ? (fr ? ' — Offre de bienvenue' : ' — Welcome offer') : ''}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            if (welcome) ...[
              Text(fr ? 'Offre : 3 mois gratuits' : 'Offer: 3 months free'),
              Text(
                fr
                    ? 'Origine : Promotion des 1 000 premiers comptes valides'
                    : 'Origin: Promotion for the first 1,000 valid accounts',
              ),
              Text(fr ? 'Prix : Gratuit' : 'Price: Free'),
            ] else if (administrative)
              Text(
                fr
                    ? 'Origine : Attribution administrative'
                    : 'Origin: Administrative grant',
              )
            else if (canRenew)
              Text(
                '${fr ? 'Paiement' : 'Payment'} : ${billingProvider(info.provider, fr)}',
              ),
            if (expiry != null)
              Text(
                '${canRenew && info.autoRenewEnabled ? (fr ? 'Renouvellement le' : 'Renews on') : (fr ? 'Expire le' : 'Expires on')} $expiry',
              )
            else
              Text(
                fr
                    ? 'Date d’expiration non communiquée'
                    : 'Expiration date not provided',
              ),
            Text(
              '${fr ? 'Renouvellement automatique' : 'Automatic renewal'} : ${!canRenew
                  ? (fr ? 'Non applicable' : 'Not applicable')
                  : info.autoRenewEnabled
                  ? (fr ? 'Activé' : 'Enabled')
                  : (fr ? 'Désactivé' : 'Disabled')}',
            ),
            if (info.hasPaidSubscription && info.isPromotionalVip)
              Text(
                '${fr ? 'Abonnement payant conservé' : 'Existing paid membership'} : ${info.baseDisplayName}',
              ),
            if (canRenew && onManage != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onManage,
                icon: const Icon(Icons.settings_outlined),
                label: Text(fr ? 'Gérer' : 'Manage'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlatinumBenefitsCard extends StatefulWidget {
  const _PlatinumBenefitsCard();
  @override
  State<_PlatinumBenefitsCard> createState() => _PlatinumBenefitsCardState();
}

class _PlatinumBenefitsCardState extends State<_PlatinumBenefitsCard> {
  late Future<Map<String, dynamic>> benefits;
  Timer? _refreshTimer;
  int _revision = 0;
  String? requestId;
  bool activating = false;
  @override
  void initState() {
    super.initState();
    benefits = MapLovRepository.instance.platinumBenefits();
    _revision = PurchaseService.instance.verificationRevision;
    PurchaseService.instance.addListener(_purchaseChanged);
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() => benefits = MapLovRepository.instance.platinumBenefits());
      }
    });
  }

  void _purchaseChanged() {
    final revision = PurchaseService.instance.verificationRevision;
    if (mounted && revision != _revision) {
      _revision = revision;
      setState(() => benefits = MapLovRepository.instance.platinumBenefits());
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    PurchaseService.instance.removeListener(_purchaseChanged);
    super.dispose();
  }

  Future<void> _activate() async {
    if (activating) return;
    setState(() => activating = true);
    requestId ??= const Uuid().v4();
    try {
      await MapLovRepository.instance.activatePlatinumBoost(requestId!);
      requestId = null;
      if (mounted) {
        setState(() => benefits = MapLovRepository.instance.platinumBenefits());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Activation indisponible. Vous pouvez réessayer.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => activating = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: benefits,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              Localizations.localeOf(context).languageCode == 'fr'
                  ? 'Avantages Platinum temporairement indisponibles.'
                  : 'Platinum benefits are temporarily unavailable.',
            ),
          ),
        );
      }
      if (!snapshot.hasData) return const SizedBox.shrink();
      final data = snapshot.data!;
      final boosts = (data['boosts'] as num?)?.toInt() ?? 0;
      final likes = (data['super_likes'] as num?)?.toInt() ?? 0;
      if (data['eligible'] != true && boosts == 0 && likes == 0) {
        return const SizedBox.shrink();
      }
      return PlatinumBenefitsDetails(
        data: data,
        activating: activating,
        onActivate: _activate,
      );
    },
  );
}

class PlatinumBenefitsDetails extends StatelessWidget {
  const PlatinumBenefitsDetails({
    super.key,
    required this.data,
    required this.onActivate,
    this.activating = false,
  });
  final Map<String, dynamic> data;
  final VoidCallback onActivate;
  final bool activating;
  @override
  Widget build(BuildContext context) {
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final boosts = (data['boosts'] as num?)?.toInt() ?? 0;
    final likes = (data['super_likes'] as num?)?.toInt() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fr ? 'Mes avantages Platinum' : 'My Platinum benefits',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              fr
                  ? '4 Boosts par mois · 30 minutes chacun'
                  : '4 Boosts per month · 30 minutes each',
            ),
            Text(
              '${fr ? 'Utilisés' : 'Used'} : ${data['boosts_used'] ?? 0} · ${fr ? 'Restants' : 'Remaining'} : $boosts',
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: activating || boosts == 0 ? null : onActivate,
              icon: const Icon(Icons.rocket_launch_rounded),
              label: Text(
                fr
                    ? 'Activer un Boost de 30 minutes'
                    : 'Activate one 30-minute Boost',
              ),
            ),
            const SizedBox(height: 12),
            Text('Super Likes Platinum : $likes'),
            Text(
              '${fr ? 'Super Likes indépendants' : 'Independent Super Likes'} : ${data['independent_super_likes'] ?? '—'}',
            ),
            Text(
              '${fr ? 'Total utilisable' : 'Usable total'} : ${data['total_super_likes'] ?? '—'}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (data['eligible'] == true && data['next_allocation_at'] != null)
              Text(
                '${fr ? 'Prochaine allocation' : 'Next allocation'} : ${formatBillingDate(data['next_allocation_at'], Localizations.localeOf(context).toLanguageTag())}',
              ),
          ],
        ),
      ),
    );
  }
}
