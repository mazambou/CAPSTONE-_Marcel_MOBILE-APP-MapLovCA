part of '../../app.dart';

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  RangeValues ages = const RangeValues(24, 38);
  String searchMode = 'Near me';
  double distance = 100;
  String selectedCity = 'Any city';
  String preferredCountry = 'Canada';
  String preferredRegion = 'Any region';
  String residenceCountry = 'Canada';
  String residenceRegion = 'Any region';
  String residenceCity = 'Any city';
  String? soughtGender;
  String relationshipGoal = 'Any';
  String language = 'Any language';
  String personality = 'Any personality';
  Set<String> selectedBodyTypes = <String>{};
  bool showSilhouetteChoices = false;
  bool requiredLanguage = false;
  bool requiredGoal = false;
  bool loading = true;
  bool saving = false;
  bool premiumPlus = false;
  bool vipAvailable = false;
  bool showingGenderSuggestion = false;
  List<String> savedOriginCountries = const [];
  List<String> savedOriginRegions = const [];
  List<String> savedOriginCities = const [];
  DiscoveryFilters savedFilters = const DiscoveryFilters();
  List<Map<String, dynamic>> upcomingArrivals = const [];
  int _geographyRequest = 0;
  bool loadingGeography = false;
  String? geographyError;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _loadCountries();
    final saved = await MapLovRepository.instance.myPreferences();
    final profile = await MapLovRepository.instance.myProfileDetails();
    final subscription = await MapLovRepository.instance.subscriptionInfo();
    final arrivals = subscription.isVip
        ? await MapLovRepository.instance.myUpcomingArrivals()
        : const <Map<String, dynamic>>[];
    final loadedPreferredCountry = saved.countries.firstOrNull ?? 'Canada';
    final loadedPreferredRegion = saved.regions.firstOrNull ?? 'Any region';
    final loadedResidenceCountry =
        profile?['country_name'] as String? ?? residenceCountry;
    await _loadRegions(loadedResidenceCountry);
    if (loadedPreferredCountry != loadedResidenceCountry) {
      await _loadRegions(loadedPreferredCountry);
    }
    if (loadedPreferredRegion != 'Any region') {
      await _loadCities(loadedPreferredCountry, loadedPreferredRegion);
    }
    if (!mounted) return;
    setState(() {
      savedFilters = saved;
      ages = RangeValues(
        saved.minimumAge.toDouble(),
        saved.maximumAge.toDouble(),
      );
      final savedSearchMode = switch (saved.locationMode) {
        'my_country' => 'My country',
        'specific_country' || 'worldwide' => 'International',
        _ => 'Near me',
      };
      searchMode = subscription.isPremium ? savedSearchMode : 'Near me';
      distance = saved.distanceKm.toDouble().clamp(1, 100);
      selectedCity = saved.cities.firstOrNull ?? 'Any city';
      final shouldSuggestGenders =
          saved.genders.isEmpty &&
          AuthService.instance.requiresPreferencesCompletion;
      soughtGender = shouldSuggestGenders
          ? _defaultSoughtGender(profile?['gender'] as String?)
          : saved.genders.firstOrNull == null
          ? null
          : _displayGenderFilterValue(saved.genders.first);
      showingGenderSuggestion = shouldSuggestGenders && soughtGender != null;
      relationshipGoal = saved.relationshipGoals.firstOrNull ?? 'Any';
      language = saved.languages.firstOrNull ?? 'Any language';
      personality = saved.personalities.firstOrNull ?? 'Any personality';
      selectedBodyTypes = saved.bodyTypes.toSet();
      showSilhouetteChoices = selectedBodyTypes.isNotEmpty;
      preferredCountry = loadedPreferredCountry;
      preferredRegion = loadedPreferredRegion;
      residenceCountry = loadedResidenceCountry;
      residenceRegion =
          profile?['residence_region'] as String? ?? residenceRegion;
      residenceCity = profile?['city'] as String? ?? residenceCity;
      requiredLanguage = saved.requiredLanguages;
      requiredGoal =
          saved.requiredRelationshipGoal && relationshipGoal != 'Any';
      premiumPlus = subscription.isPremium;
      vipAvailable = subscription.isVip;
      upcomingArrivals = arrivals;
      savedOriginCountries = saved.originCountries;
      savedOriginRegions = saved.originRegions;
      savedOriginCities = saved.originCities;
      loading = false;
    });
  }

  Future<void> _changePreferredCountry(String? value) async {
    final country = value ?? 'Canada';
    final request = ++_geographyRequest;
    setState(() {
      loadingGeography = true;
      geographyError = null;
      preferredCountry = country;
      preferredRegion = 'Any region';
      selectedCity = 'Any city';
    });
    try {
      await _loadRegions(country);
      if (mounted && request == _geographyRequest) setState(() {});
    } catch (_) {
      if (mounted && request == _geographyRequest) {
        setState(() => geographyError = 'Unable to load regions.');
      }
    } finally {
      if (mounted && request == _geographyRequest) {
        setState(() => loadingGeography = false);
      }
    }
  }

  Future<void> _changePreferredRegion(String? value) async {
    final region = value ?? 'Any region';
    final request = ++_geographyRequest;
    setState(() {
      loadingGeography = region != 'Any region';
      geographyError = null;
      preferredRegion = region;
      selectedCity = 'Any city';
    });
    if (region == 'Any region') return;
    try {
      await _loadCities(preferredCountry, region);
      if (mounted && request == _geographyRequest) setState(() {});
    } catch (_) {
      if (mounted && request == _geographyRequest) {
        setState(() => geographyError = 'Unable to load cities.');
      }
    } finally {
      if (mounted && request == _geographyRequest) {
        setState(() => loadingGeography = false);
      }
    }
  }

  void _backToProfileDetails() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.profileSetup);
    }
  }

  Future<bool> _confirmRegistrationLocation() async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Enable location for Discover'),
            content: const Text(
              'MapLov uses your current GPS position to initialize Discover and calculate approximate distances. Your exact coordinates are never shown to other members, and background location is not used.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                key: const Key('confirm_registration_location'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _captureCurrentLocation({bool confirm = false}) async {
    if (!MapLovRepository.instance.isLive) return true;
    if (confirm && !await _confirmRegistrationLocation()) return false;
    try {
      await LocationService.instance.updateMyLocation();
      return true;
    } on MapLovLocationFailure catch (failure) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failure.requiresSettings
                ? '$failure Open the device settings, allow location while using MapLov, then tap Next again.'
                : 'Location permission is required to initialize Discover. Allow it, then tap Next again.',
          ),
          action: failure.requiresSettings
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: () => unawaited(
                    LocationService.instance.openRequiredSettings(failure),
                  ),
                )
              : null,
        ),
      );
      return false;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to save your location: $error')),
        );
      }
      return false;
    }
  }

  Future<void> _continue() async {
    if (loading || saving) return;
    if (soughtGender == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose one gender preference.')),
      );
      return;
    }
    if (selectedBodyTypes.isNotEmpty && !premiumPlus) {
      await _showSilhouettePlans();
      return;
    }
    final completingRegistration =
        !AuthService.instance.isConfigured ||
        AuthService.instance.requiresPreferencesCompletion;
    setState(() => saving = true);
    try {
      if (searchMode != 'Near me' && !premiumPlus) {
        setState(() => saving = false);
        final international = searchMode == 'International';
        await _requireSubscriptionFeature(
          context,
          requirement: international
              ? _SubscriptionRequirement.vip
              : _SubscriptionRequirement.premiumPlus,
          feature: international
              ? 'International discovery'
              : 'Country discovery',
          passProduct: international
              ? ExternalPaymentProduct.internationalPass24h
              : ExternalPaymentProduct.countryPass24h,
        );
        return;
      }
      await MapLovRepository.instance.savePreferences(
        DiscoveryFilters(
          minimumAge: ages.start.round(),
          maximumAge: ages.end.round(),
          distanceKm: distance.round(),
          locationMode: switch (searchMode) {
            'My country' => 'my_country',
            'International' => 'specific_country',
            _ => 'near_me',
          },
          countries: switch (searchMode) {
            'My country' => [residenceCountry],
            'International' => [preferredCountry],
            _ => const [],
          },
          countryIds: switch (searchMode) {
            'My country' => [_countryId(residenceCountry)].nonNulls.toList(),
            'International' => [_countryId(preferredCountry)].nonNulls.toList(),
            _ => const [],
          },
          regions: searchMode == 'Near me' || preferredRegion == 'Any region'
              ? const []
              : [preferredRegion],
          regionIds: searchMode == 'Near me' || preferredRegion == 'Any region'
              ? const []
              : [
                  _regionId(preferredCountry, preferredRegion),
                ].nonNulls.toList(),
          cities: searchMode != 'Near me' && selectedCity != 'Any city'
              ? [selectedCity]
              : const [],
          cityIds: searchMode != 'Near me' && selectedCity != 'Any city'
              ? [
                  _cityId(preferredCountry, preferredRegion, selectedCity),
                ].nonNulls.toList()
              : const [],
          genders: [_storedGenderFilterValue(soughtGender!)],
          relationshipGoals: relationshipGoal == 'Any'
              ? const []
              : [relationshipGoal],
          languages: language == 'Any language'
              ? const []
              : language == 'English & French'
              ? const ['English', 'French']
              : [language],
          personalities: personality == 'Any personality'
              ? const []
              : [personality],
          originCountries: savedOriginCountries,
          originCountryIds: savedFilters.originCountryIds,
          originRegions: savedOriginRegions,
          originRegionIds: savedFilters.originRegionIds,
          originCities: savedOriginCities,
          originCityIds: savedFilters.originCityIds,
          religions: savedFilters.religions,
          bodyTypes: selectedBodyTypes
              .where(
                (value) =>
                    _bodyTypeAllowedForSoughtGender(value, soughtGender!),
              )
              .toList(growable: false),
          eyeColors: savedFilters.eyeColors,
          hairColors: savedFilters.hairColors,
          minimumHeightCm: savedFilters.minimumHeightCm,
          maximumHeightCm: savedFilters.maximumHeightCm,
          childrenPreferences: savedFilters.childrenPreferences,
          relationshipStatuses: savedFilters.relationshipStatuses,
          educationLevels: savedFilters.educationLevels,
          beardStyles: savedFilters.beardStyles,
          smokingStatuses: savedFilters.smokingStatuses,
          professionCategories: savedFilters.professionCategories,
          incomeLevels: savedFilters.incomeLevels,
          photoVerifiedOnly: savedFilters.photoVerifiedOnly,
          verifiedOnly: savedFilters.verifiedOnly,
          activeTodayOnly: savedFilters.activeTodayOnly,
          interestSlugs: savedFilters.interestSlugs,
          interestImportance: savedFilters.interestImportance,
          premiumOnly: savedFilters.premiumOnly,
          vipOnly: savedFilters.vipOnly,
          mostLikedFirst: savedFilters.mostLikedFirst,
          requiredGenders: true,
          requiredLocation: true,
          requiredLanguages: requiredLanguage,
          requiredRelationshipGoal: requiredGoal && relationshipGoal != 'Any',
        ),
      );
      if (!await _captureCurrentLocation(confirm: completingRegistration)) {
        return;
      }
      await AuthService.instance.markPreferencesCompleted();
      if (!mounted) return;
      if (!AuthService.instance.isConfigured ||
          AuthService.instance.isPhoneRequirementSatisfied) {
        if (completingRegistration) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            AppRoutes.home,
            (_) => false,
          );
          return;
        }
        if (Navigator.canPop(context)) Navigator.pop(context);
        return;
      }
      Navigator.pushNamed(context, AppRoutes.verifyPhone);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to save preferences: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _openSilhouetteChoices() async {
    if (showSilhouetteChoices) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Silhouette search')),
        content: Text(
          dialogContext.tr(
            'Only Premium Plus and Premium VIP members can search by silhouette. You can choose silhouettes now and view the eligible plans after validating your selection.',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      setState(() => showSilhouetteChoices = true);
    }
  }

  Future<void> _showSilhouettePlans() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PremiumScreen(onlySilhouettePlans: true),
      ),
    );
    final subscription = await MapLovRepository.instance.subscriptionInfo();
    if (mounted) setState(() => premiumPlus = subscription.isPremium);
  }

  void _selectSilhouettes(Set<String> values) {
    setState(() => selectedBodyTypes = values);
    if (values.isNotEmpty && !premiumPlus) {
      unawaited(_showSilhouettePlans());
    }
  }

  Future<void> _changeSearchMode(String value) async {
    final international = value == 'International';
    final subscription = await MapLovRepository.instance.subscriptionInfo();
    final passActive = value == 'Near me'
        ? false
        : await MapLovRepository.instance.hasActivePaymentEntitlement(
            international ? 'international_pass' : 'country_pass',
          );
    final available =
        value == 'Near me' ||
        (international ? subscription.isVip : subscription.isPremium) ||
        passActive;
    if (!mounted) return;
    if (available) {
      setState(() {
        if (searchMode != value) {
          preferredRegion = 'Any region';
          selectedCity = 'Any city';
        }
        searchMode = value;
      });
      return;
    }
    final granted = await _requireSubscriptionFeature(
      context,
      requirement: international
          ? _SubscriptionRequirement.vip
          : _SubscriptionRequirement.premiumPlus,
      feature: international ? 'International discovery' : 'Country discovery',
      passProduct: international
          ? ExternalPaymentProduct.internationalPass24h
          : ExternalPaymentProduct.countryPass24h,
    );
    if (granted && mounted) {
      setState(() {
        premiumPlus = true;
        preferredRegion = 'Any region';
        selectedCity = 'Any city';
        searchMode = value;
      });
      return;
    }
    return;
  }

  Future<void> _editUpcomingArrival([Map<String, dynamic>? existing]) async {
    if (!vipAvailable) {
      await _requireSubscriptionFeature(
        context,
        requirement: _SubscriptionRequirement.vip,
        feature: 'Arrive bientôt',
      );
      return;
    }
    if (existing == null &&
        upcomingArrivals.where((item) => item['is_active'] != false).length >=
            3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You can add up to 3 active destinations.'),
        ),
      );
      return;
    }
    var country =
        existing?['country_name'] as String? ??
        _worldCountries.firstWhere(
          (value) => value != residenceCountry,
          orElse: () => 'France',
        );
    var region = existing?['region_name'] as String?;
    var city = existing?['city_name'] as String?;
    var month = DateTime.tryParse(existing?['arrival_month'] as String? ?? '');
    var active = existing?['is_active'] as bool? ?? true;
    var loadingRegions = false;
    var loadingCities = false;
    var dialogRequest = 0;
    await _loadRegions(country);
    if (region != null) await _loadCities(country, region);
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final regions = _regionsByCountry[country] ?? const <String>[];
          final cities = region == null
              ? const <String>[]
              : _citiesForCountryRegion(country, region!);
          return AlertDialog(
            title: Text(
              existing == null ? 'Add a destination' : 'Edit destination',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: country,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('Country'),
                    ),
                    items: _worldCountries
                        .where((value) => value != residenceCountry)
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) async {
                      final selected = value ?? country;
                      final request = ++dialogRequest;
                      setDialogState(() {
                        country = selected;
                        region = null;
                        city = null;
                        loadingRegions = true;
                        loadingCities = false;
                      });
                      try {
                        await _loadRegions(selected);
                        if (request == dialogRequest && dialogContext.mounted) {
                          setDialogState(() {});
                        }
                      } finally {
                        if (request == dialogRequest && dialogContext.mounted) {
                          setDialogState(() => loadingRegions = false);
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: regions.contains(region) ? region : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('Region (optional)'),
                      suffixIcon: loadingRegions
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : null,
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Entire country'),
                      ),
                      ...regions.map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      ),
                    ],
                    onChanged: loadingRegions
                        ? null
                        : (value) async {
                            final selected = value == null || value.isEmpty
                                ? null
                                : value;
                            final request = ++dialogRequest;
                            setDialogState(() {
                              region = selected;
                              city = null;
                              loadingCities = selected != null;
                            });
                            if (selected == null) return;
                            try {
                              await _loadCities(country, selected);
                              if (request == dialogRequest &&
                                  dialogContext.mounted) {
                                setDialogState(() {});
                              }
                            } finally {
                              if (request == dialogRequest &&
                                  dialogContext.mounted) {
                                setDialogState(() => loadingCities = false);
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cities.contains(city) ? city : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('City (optional)'),
                      suffixIcon: loadingCities
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : null,
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Entire region'),
                      ),
                      ...cities.map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      ),
                    ],
                    onChanged: region == null || loadingCities
                        ? null
                        : (value) => setDialogState(
                            () => city = value == null || value.isEmpty
                                ? null
                                : value,
                          ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Arrival month (optional)'),
                    subtitle: Text(
                      month == null
                          ? 'Not specified'
                          : DateFormat.yMMMM().format(month!),
                    ),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final now = DateTime.now();
                      final selected = await showDatePicker(
                        context: dialogContext,
                        initialDate: month ?? now,
                        firstDate: DateTime(now.year, now.month),
                        lastDate: DateTime(now.year + 5, 12, 31),
                      );
                      if (selected != null) {
                        setDialogState(
                          () => month = DateTime(selected.year, selected.month),
                        );
                      }
                    },
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active'),
                    value: active,
                    onChanged: (value) => setDialogState(() => active = value),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (saved != true) return;
    try {
      await MapLovRepository.instance.saveUpcomingArrival(
        id: existing?['id'] as String?,
        country: country,
        region: region,
        city: city,
        arrivalMonth: month,
        isActive: active,
      );
      final arrivals = await MapLovRepository.instance.myUpcomingArrivals();
      if (mounted) setState(() => upcomingArrivals = arrivals);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to save destination: $error')),
        );
      }
    }
  }

  Future<void> _deleteUpcomingArrival(Map<String, dynamic> destination) async {
    try {
      await MapLovRepository.instance.deleteUpcomingArrival(
        destination['id'] as String,
      );
      final arrivals = await MapLovRepository.instance.myUpcomingArrivals();
      if (mounted) setState(() => upcomingArrivals = arrivals);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to delete destination: $error')),
        );
      }
    }
  }

  Widget _upcomingArrivalsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionTitle(context.tr('✈️ Coming soon')),
      Text(
        context.tr(
          'If you plan to travel to the locations selected above, use this section to meet people there before you arrive. Your real residence stays unchanged.',
        ),
        style: const TextStyle(color: AppColors.grayText),
      ),
      const SizedBox(height: 10),
      if (vipAvailable)
        ...upcomingArrivals.map((item) {
          final parts = <String>[
            if ((item['city_name'] as String? ?? '').isNotEmpty)
              item['city_name'] as String,
            if ((item['region_name'] as String? ?? '').isNotEmpty)
              item['region_name'] as String,
            item['country_name'] as String? ?? '',
          ];
          final month = DateTime.tryParse(
            item['arrival_month'] as String? ?? '',
          );
          return Card(
            child: ListTile(
              leading: Icon(
                Icons.flight_land,
                color: item['is_active'] == false
                    ? AppColors.grayText
                    : const Color(0xFFD4AF37),
              ),
              title: Text(parts.join(', ')),
              subtitle: Text(
                [
                  if (month != null) DateFormat.yMMMM().format(month),
                  item['is_active'] == false ? 'Inactive' : 'Active',
                ].join(' • '),
              ),
              onTap: () => unawaited(_editUpcomingArrival(item)),
              trailing: IconButton(
                tooltip: context.tr('Delete'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () => unawaited(_deleteUpcomingArrival(item)),
              ),
            ),
          );
        }),
      OutlinedButton.icon(
        key: const Key('manage_upcoming_arrival'),
        onPressed: () => unawaited(_editUpcomingArrival()),
        icon: Icon(vipAvailable ? Icons.add_location_alt : Icons.lock),
        label: Text(vipAvailable ? 'Add a destination' : 'Unlock with VIP'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => _AppPage(
    title: 'Dating preferences',
    children: [
      const Text(
        'Tell MapLov who you would like to meet. These preferences improve your compatibility results.',
        style: TextStyle(color: AppColors.grayText),
      ),
      const _SectionTitle('Who you want to meet'),
      _GenderSingleSelector(
        selected: soughtGender,
        onChanged: (value) => setState(() {
          soughtGender = value;
          showingGenderSuggestion = false;
        }),
      ),
      if (showingGenderSuggestion)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Suggested from your profile. Confirm or change this choice.',
            style: TextStyle(color: AppColors.grayText, fontSize: 13),
          ),
        ),
      const SizedBox(height: 14),
      Text('Age range: ${ages.start.round()}–${ages.end.round()}'),
      RangeSlider(
        values: ages,
        min: 18,
        max: 80,
        onChanged: (value) => setState(() => ages = value),
      ),
      const _SectionTitle('Silhouette search'),
      if (!showSilhouetteChoices)
        OutlinedButton.icon(
          key: const Key('open_registration_silhouettes'),
          onPressed: _openSilhouetteChoices,
          icon: const Icon(Icons.accessibility_new_outlined),
          label: Text(context.tr('Choose silhouettes')),
        )
      else
        _BodyTypeSelector(
          selected: selectedBodyTypes,
          onChanged: _selectSilhouettes,
          enabledGalleries: soughtGender == null
              ? const <String>{}
              : _enabledBodyGalleries({soughtGender!}),
          multiple: true,
          requireValidation: true,
          prompt: 'Choose the body shapes you would like to meet',
        ),
      const _SectionTitle('Search location'),
      if (loadingGeography) const LinearProgressIndicator(),
      if (geographyError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            geographyError!,
            style: const TextStyle(color: Colors.red),
          ),
        ),
      _SearchLocationSelector(
        mode: searchMode,
        distance: distance,
        selectedCity: selectedCity,
        selectedCountry: preferredCountry,
        selectedRegion: preferredRegion,
        residenceCountry: residenceCountry,
        residenceRegion: residenceRegion,
        residenceCity: residenceCity,
        onModeChanged: (value) => unawaited(_changeSearchMode(value)),
        onDistanceChanged: (value) => setState(() => distance = value),
        onCityChanged: (value) =>
            setState(() => selectedCity = value ?? 'Any city'),
        onCountryChanged: (value) => unawaited(_changePreferredCountry(value)),
        onRegionChanged: (value) => unawaited(_changePreferredRegion(value)),
      ),
      if (searchMode != 'Near me') _upcomingArrivalsSection(),
      const _SectionTitle('Compatibility priorities'),
      DropdownButtonFormField<String>(
        initialValue: relationshipGoal,
        decoration: InputDecoration(labelText: context.tr('Relationship goal')),
        items: ['Any', 'Long-term', 'Dating', 'Friendship', 'Networking']
            .map((value) => DropdownMenuItem(value: value, child: Text(value)))
            .toList(),
        onChanged: (value) => setState(() {
          relationshipGoal = value ?? relationshipGoal;
          if (relationshipGoal == 'Any') requiredGoal = false;
        }),
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Required relationship goal'),
        value: requiredGoal,
        onChanged: relationshipGoal == 'Any'
            ? null
            : (value) => setState(() => requiredGoal = value),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: language,
        decoration: InputDecoration(labelText: context.tr('Languages')),
        items: ['English & French', 'English', 'French', 'Any language']
            .map((value) => DropdownMenuItem(value: value, child: Text(value)))
            .toList(),
        onChanged: (value) => setState(() => language = value ?? language),
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Required language criterion'),
        value: requiredLanguage,
        onChanged: (value) => setState(() => requiredLanguage = value),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: personality,
        decoration: InputDecoration(labelText: context.tr('Personality')),
        items:
            [
                  'Any personality',
                  'Calm',
                  'Creative',
                  'Adventurous',
                  'Intellectual',
                ]
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
        onChanged: (value) =>
            setState(() => personality = value ?? personality),
      ),
      const SizedBox(height: 20),
      _PrimaryButton(
        loading
            ? 'Loading…'
            : saving
            ? 'Saving…'
            : 'Next',
        onPressed: _continue,
      ),
      TextButton.icon(
        key: const Key('preferences_back_to_profile'),
        onPressed: saving ? null : _backToProfileDetails,
        icon: const Icon(Icons.arrow_back),
        label: const Text('Back to profile details'),
      ),
    ],
  );
}
