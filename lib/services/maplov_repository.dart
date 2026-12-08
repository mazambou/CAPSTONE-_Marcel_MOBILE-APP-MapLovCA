import '../config/commercial_catalog.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config/supabase_config.dart';
import '../data/mock_data.dart';
import '../models/user_profile.dart';
import '../models/platinum_contact.dart';
import 'auth_service.dart';
import 'billing_presentation.dart';

class FaceVerificationException implements Exception {
  const FaceVerificationException(
    this.code,
    this.message, {
    this.rejectedPhotoIds = const [],
  });

  final String code;
  final String message;
  final List<String> rejectedPhotoIds;

  bool get rejectsRegistration => code == 'duplicate_account_detected';

  @override
  String toString() => message;
}

class AdminAccountDeletionException implements Exception {
  const AdminAccountDeletionException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

class ReportSubmissionException implements Exception {
  const ReportSubmissionException(this.code);

  final String code;

  @override
  String toString() => code;
}

class DiscoveryFilters {
  const DiscoveryFilters({
    this.minimumAge = 18,
    this.maximumAge = 80,
    this.distanceKm = 100,
    this.locationMode = 'near_me',
    this.countries = const [],
    this.regions = const [],
    this.cities = const [],
    this.countryIds = const [],
    this.regionIds = const [],
    this.cityIds = const [],
    this.originCountries = const [],
    this.originRegions = const [],
    this.originCities = const [],
    this.originCountryIds = const [],
    this.originRegionIds = const [],
    this.originCityIds = const [],
    this.languages = const [],
    this.relationshipGoals = const [],
    this.verifiedOnly = false,
    this.activeTodayOnly = false,
    this.genders = const [],
    this.personalities = const [],
    this.interestSlugs = const [],
    this.religions = const [],
    this.bodyTypes = const [],
    this.eyeColors = const [],
    this.hairColors = const [],
    this.minimumHeightCm,
    this.maximumHeightCm,
    this.childrenPreferences = const [],
    this.relationshipStatuses = const [],
    this.educationLevels = const [],
    this.beardStyles = const [],
    this.smokingStatuses = const [],
    this.professionCategories = const [],
    this.incomeLevels = const [],
    this.photoVerifiedOnly = false,
    this.interestImportance = 1,
    this.requiredGenders = false,
    this.requiredLocation = false,
    this.requiredLanguages = false,
    this.requiredRelationshipGoal = false,
    this.premiumOnly = false,
    this.vipOnly = false,
    this.mostLikedFirst = false,
  });

  final int minimumAge;
  final int maximumAge;
  final int distanceKm;
  final String locationMode;
  final List<String> countries;
  final List<String> regions;
  final List<String> cities;
  final List<String> countryIds;
  final List<String> regionIds;
  final List<String> cityIds;
  final List<String> originCountries;
  final List<String> originRegions;
  final List<String> originCities;
  final List<String> originCountryIds;
  final List<String> originRegionIds;
  final List<String> originCityIds;
  final List<String> languages;
  final List<String> relationshipGoals;
  final bool verifiedOnly;
  final bool activeTodayOnly;
  final List<String> genders;
  final List<String> personalities;
  final List<String> interestSlugs;
  final List<String> religions;
  final List<String> bodyTypes;
  final List<String> eyeColors;
  final List<String> hairColors;
  final int? minimumHeightCm;
  final int? maximumHeightCm;
  final List<String> childrenPreferences;
  final List<String> relationshipStatuses;
  final List<String> educationLevels;
  final List<String> beardStyles;
  final List<String> smokingStatuses;
  final List<String> professionCategories;
  final List<String> incomeLevels;
  final bool photoVerifiedOnly;
  final int interestImportance;
  final bool requiredGenders;
  final bool requiredLocation;
  final bool requiredLanguages;
  final bool requiredRelationshipGoal;
  final bool premiumOnly;
  final bool vipOnly;
  final bool mostLikedFirst;

  bool get hasOptionalCriteria =>
      minimumAge != 18 ||
      maximumAge != 80 ||
      distanceKm != 100 ||
      locationMode != 'near_me' ||
      countries.isNotEmpty ||
      regions.isNotEmpty ||
      cities.isNotEmpty ||
      countryIds.isNotEmpty ||
      regionIds.isNotEmpty ||
      cityIds.isNotEmpty ||
      originCountries.isNotEmpty ||
      originRegions.isNotEmpty ||
      originCities.isNotEmpty ||
      originCountryIds.isNotEmpty ||
      originRegionIds.isNotEmpty ||
      originCityIds.isNotEmpty ||
      (requiredLanguages && languages.isNotEmpty) ||
      (requiredRelationshipGoal && relationshipGoals.isNotEmpty) ||
      verifiedOnly ||
      activeTodayOnly ||
      interestSlugs.isNotEmpty ||
      religions.isNotEmpty ||
      bodyTypes.isNotEmpty ||
      eyeColors.isNotEmpty ||
      hairColors.isNotEmpty ||
      minimumHeightCm != null ||
      maximumHeightCm != null ||
      childrenPreferences.isNotEmpty ||
      relationshipStatuses.isNotEmpty ||
      educationLevels.isNotEmpty ||
      beardStyles.isNotEmpty ||
      smokingStatuses.isNotEmpty ||
      professionCategories.isNotEmpty ||
      incomeLevels.isNotEmpty ||
      photoVerifiedOnly ||
      premiumOnly ||
      vipOnly;

  DiscoveryFilters resetOptionalCriteria() => DiscoveryFilters(
    genders: genders.take(1).toList(growable: false),
    requiredGenders: genders.isNotEmpty,
    requiredLocation: true,
  );

  Map<String, Object?> toDatabase() => {
    'minimum_age': minimumAge,
    'maximum_age': maximumAge,
    'distance_km': distanceKm,
    'location_mode': locationMode,
    'country_codes': countries,
    'regions': regions,
    'cities': cities,
    'country_ids': countryIds,
    'region_ids': regionIds,
    'city_ids': cityIds,
    'origin_country_names': originCountries,
    'origin_regions': originRegions,
    'origin_cities': originCities,
    'origin_country_ids': originCountryIds,
    'origin_region_ids': originRegionIds,
    'origin_city_ids': originCityIds,
    'languages': languages,
    'relationship_goals': relationshipGoals,
    'verified_only': verifiedOnly,
    'active_today_only': activeTodayOnly,
    'genders': genders,
    'personalities': personalities,
    'interest_slugs': interestSlugs,
    'religions': religions,
    'body_types': bodyTypes,
    'eye_colors': eyeColors,
    'hair_colors': hairColors,
    'minimum_height_cm': minimumHeightCm,
    'maximum_height_cm': maximumHeightCm,
    'children_preferences': childrenPreferences,
    'relationship_statuses': relationshipStatuses,
    'education_levels': educationLevels,
    'beard_styles': beardStyles,
    'smoking_statuses': smokingStatuses,
    'profession_categories': professionCategories,
    'income_levels': incomeLevels,
    'photo_verified_only': photoVerifiedOnly,
    'interest_importance': interestImportance,
    'required_genders': requiredGenders,
    'required_location': requiredLocation,
    'required_languages': requiredLanguages,
    'required_relationship_goal': requiredRelationshipGoal,
    'premium_only': premiumOnly,
    'vip_only': vipOnly,
    'most_liked_first': mostLikedFirst,
  };

  factory DiscoveryFilters.fromDatabase(Map<String, dynamic> row) {
    final minimumAge = (row['minimum_age'] as int? ?? 18).clamp(18, 80);
    final rawMaximumAge = (row['maximum_age'] as int? ?? 80).clamp(18, 80);
    final maximumAge = rawMaximumAge < minimumAge ? minimumAge : rawMaximumAge;
    return DiscoveryFilters(
      minimumAge: minimumAge,
      maximumAge: maximumAge,
      distanceKm: row['distance_km'] as int? ?? 100,
      locationMode: row['location_mode'] as String? ?? 'near_me',
      countries: List<String>.from(row['country_codes'] ?? const []),
      regions: List<String>.from(row['regions'] ?? const []),
      cities: List<String>.from(row['cities'] ?? const []),
      countryIds: List<String>.from(row['country_ids'] ?? const []),
      regionIds: List<String>.from(row['region_ids'] ?? const []),
      cityIds: List<String>.from(row['city_ids'] ?? const []),
      originCountries: List<String>.from(
        row['origin_country_names'] ?? const [],
      ),
      originRegions: List<String>.from(row['origin_regions'] ?? const []),
      originCities: List<String>.from(row['origin_cities'] ?? const []),
      originCountryIds: List<String>.from(
        row['origin_country_ids'] ?? const [],
      ),
      originRegionIds: List<String>.from(row['origin_region_ids'] ?? const []),
      originCityIds: List<String>.from(row['origin_city_ids'] ?? const []),
      languages: List<String>.from(row['languages'] ?? const []),
      relationshipGoals: List<String>.from(
        row['relationship_goals'] ?? const [],
      ),
      verifiedOnly: row['verified_only'] as bool? ?? false,
      activeTodayOnly: row['active_today_only'] as bool? ?? false,
      genders: List<String>.from(row['genders'] ?? const []),
      personalities: List<String>.from(row['personalities'] ?? const []),
      interestSlugs: List<String>.from(row['interest_slugs'] ?? const []),
      religions: List<String>.from(row['religions'] ?? const []),
      bodyTypes: List<String>.from(row['body_types'] ?? const []),
      eyeColors: List<String>.from(row['eye_colors'] ?? const []),
      hairColors: List<String>.from(row['hair_colors'] ?? const []),
      minimumHeightCm: row['minimum_height_cm'] as int?,
      maximumHeightCm: row['maximum_height_cm'] as int?,
      childrenPreferences: List<String>.from(
        row['children_preferences'] ?? const [],
      ),
      relationshipStatuses: List<String>.from(
        row['relationship_statuses'] ?? const [],
      ),
      educationLevels: List<String>.from(row['education_levels'] ?? const []),
      beardStyles: List<String>.from(row['beard_styles'] ?? const []),
      smokingStatuses: List<String>.from(row['smoking_statuses'] ?? const []),
      professionCategories: List<String>.from(
        row['profession_categories'] ?? const [],
      ),
      incomeLevels: List<String>.from(row['income_levels'] ?? const []),
      photoVerifiedOnly: row['photo_verified_only'] as bool? ?? false,
      interestImportance: row['interest_importance'] as int? ?? 1,
      requiredGenders: row['required_genders'] as bool? ?? false,
      requiredLocation: row['required_location'] as bool? ?? false,
      requiredLanguages: row['required_languages'] as bool? ?? false,
      requiredRelationshipGoal:
          row['required_relationship_goal'] as bool? ?? false,
      premiumOnly: row['premium_only'] as bool? ?? false,
      vipOnly: row['vip_only'] as bool? ?? false,
      mostLikedFirst: row['most_liked_first'] as bool? ?? false,
    );
  }

  DiscoveryFilters copyWith({
    String? locationMode,
    List<String>? countries,
    List<String>? regions,
    List<String>? cities,
    List<String>? countryIds,
    List<String>? regionIds,
    List<String>? cityIds,
    List<String>? originCountries,
    List<String>? originRegions,
    List<String>? originCities,
    List<String>? originCountryIds,
    List<String>? originRegionIds,
    List<String>? originCityIds,
    bool? premiumOnly,
    bool? vipOnly,
    bool? mostLikedFirst,
  }) => DiscoveryFilters(
    minimumAge: minimumAge,
    maximumAge: maximumAge,
    distanceKm: distanceKm,
    locationMode: locationMode ?? this.locationMode,
    countries: countries ?? this.countries,
    regions: regions ?? this.regions,
    cities: cities ?? this.cities,
    countryIds: countryIds ?? this.countryIds,
    regionIds: regionIds ?? this.regionIds,
    cityIds: cityIds ?? this.cityIds,
    originCountries: originCountries ?? this.originCountries,
    originRegions: originRegions ?? this.originRegions,
    originCities: originCities ?? this.originCities,
    originCountryIds: originCountryIds ?? this.originCountryIds,
    originRegionIds: originRegionIds ?? this.originRegionIds,
    originCityIds: originCityIds ?? this.originCityIds,
    languages: languages,
    relationshipGoals: relationshipGoals,
    verifiedOnly: verifiedOnly,
    activeTodayOnly: activeTodayOnly,
    genders: genders,
    personalities: personalities,
    interestSlugs: interestSlugs,
    religions: religions,
    bodyTypes: bodyTypes,
    eyeColors: eyeColors,
    hairColors: hairColors,
    minimumHeightCm: minimumHeightCm,
    maximumHeightCm: maximumHeightCm,
    childrenPreferences: childrenPreferences,
    relationshipStatuses: relationshipStatuses,
    educationLevels: educationLevels,
    beardStyles: beardStyles,
    smokingStatuses: smokingStatuses,
    professionCategories: professionCategories,
    incomeLevels: incomeLevels,
    photoVerifiedOnly: photoVerifiedOnly,
    interestImportance: interestImportance,
    requiredGenders: requiredGenders,
    requiredLocation: requiredLocation,
    requiredLanguages: requiredLanguages,
    requiredRelationshipGoal: requiredRelationshipGoal,
    premiumOnly: premiumOnly ?? this.premiumOnly,
    vipOnly: vipOnly ?? this.vipOnly,
    mostLikedFirst: mostLikedFirst ?? this.mostLikedFirst,
  );
}

class DiscoveryPage {
  const DiscoveryPage({
    required this.profiles,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<UserProfile> profiles;
  final Map<String, dynamic>? nextCursor;
  final bool hasMore;
}

class _DiscoveryCacheEntry {
  const _DiscoveryCacheEntry(this.page, this.createdAt);

  final DiscoveryPage page;
  final DateTime createdAt;
}

class ProfileLikeResult {
  const ProfileLikeResult({required this.liked, required this.matched});
  final bool liked;
  final bool matched;
}

class PhotoReactionState {
  const PhotoReactionState({
    this.likedPhotoIds = const {},
    this.superLikedPhotoIds = const {},
  });

  final Set<String> likedPhotoIds;
  final Set<String> superLikedPhotoIds;
}

class MatchItem {
  const MatchItem({
    required this.id,
    required this.profile,
    required this.date,
  });
  final String id;
  final UserProfile profile;
  final DateTime date;
}

class PostCommentItem {
  const PostCommentItem({
    required this.id,
    required this.author,
    required this.body,
    required this.mine,
  });
  final String id;
  final UserProfile author;
  final String body;
  final bool mine;
}

class SubscriptionInfo {
  const SubscriptionInfo({
    this.tier = 'free',
    this.baseTier = 'free',
    this.status = 'active',
    this.provider,
    this.renewsAt,
    this.autoRenewEnabled = false,
    this.history = const [],
    this.isPromotionalVip = false,
    this.promotionActive = false,
    this.promotionMemberCount = 0,
    this.promotionThreshold = 1000,
    this.sourceMetadata = const {},
  });
  final String tier;
  final String baseTier;
  final String status;
  final String? provider;
  final DateTime? renewsAt;
  final bool autoRenewEnabled;
  final List<Map<String, dynamic>> history;
  final bool isPromotionalVip;
  final bool promotionActive;
  final int promotionMemberCount;
  final int promotionThreshold;
  final Map<String, dynamic> sourceMetadata;
  SubscriptionOrigin get origin => subscriptionOrigin(
    provider: provider,
    tier: baseTier,
    promotional: isPromotionalVip,
    metadata: sourceMetadata,
  );

  bool get isPlatinum => tier == 'platinum';
  bool get isPremium => tier == 'plus' || isVip;
  bool get isVip => tier == 'elite' || tier == 'vip' || isPlatinum;
  bool get isElite => isVip;
  bool get hasPaidSubscription =>
      origin == SubscriptionOrigin.paid &&
      (baseTier == 'plus' ||
          baseTier == 'elite' ||
          baseTier == 'vip' ||
          baseTier == 'platinum');
  String get baseDisplayName => baseTier == 'platinum'
      ? 'Platinum'
      : baseTier == 'elite' || baseTier == 'vip'
      ? 'VIP'
      : baseTier == 'plus'
      ? 'Plus'
      : 'Standard';
  String get displayName => isPlatinum
      ? 'Platinum'
      : isVip
      ? 'VIP'
      : tier == 'plus'
      ? 'Plus'
      : 'Free';
}

class FriendshipItem {
  const FriendshipItem({
    required this.id,
    required this.profile,
    required this.status,
    required this.sentByMe,
  });
  final String id;
  final UserProfile profile;
  final String status;
  final bool sentByMe;
}

class FriendSuggestion {
  const FriendSuggestion({
    required this.profile,
    required this.compatibilityScore,
    required this.visitedProfile,
    required this.likedContent,
    required this.commentedContent,
    required this.sentMessage,
    this.visitorOnlyLocked = false,
    this.friendshipId,
    this.friendshipStatus,
    this.requestSentByMe = false,
  });

  final UserProfile? profile;
  final int compatibilityScore;
  final bool visitedProfile;
  final bool likedContent;
  final bool commentedContent;
  final bool sentMessage;
  final bool visitorOnlyLocked;
  final String? friendshipId;
  final String? friendshipStatus;
  final bool requestSentByMe;
}

class FriendSuggestionsPage {
  const FriendSuggestionsPage({
    required this.items,
    required this.nextOffset,
    required this.hasMore,
  });

  final List<FriendSuggestion> items;
  final int nextOffset;
  final bool hasMore;
}

class ConversationItem {
  const ConversationItem({
    required this.id,
    required this.profile,
    required this.preview,
    required this.updatedAt,
    this.unread = 0,
    this.blockedByMe = false,
  });
  final String id;
  final UserProfile profile;
  final String preview;
  final DateTime updatedAt;
  final int unread;
  final bool blockedByMe;
}

class MapLovMessage {
  const MapLovMessage({
    required this.id,
    required this.senderId,
    required this.kind,
    required this.createdAt,
    this.body,
    this.mediaUrl,
    this.mediaBytes,
    this.deleted = false,
    this.read = false,
    this.replyToId,
    this.replyPreview,
    this.reactions = const [],
  });
  final String id;
  final String senderId;
  final String kind;
  final String? body;
  final String? mediaUrl;
  final Uint8List? mediaBytes;
  final DateTime createdAt;
  final bool deleted;
  final bool read;
  final String? replyToId;
  final String? replyPreview;
  final List<Map<String, String>> reactions;
}

class MapLovPost {
  const MapLovPost({
    required this.id,
    required this.author,
    required this.body,
    required this.createdAt,
    this.mediaUrl,
    this.likes = 0,
    this.comments = 0,
    this.likedByMe = false,
    this.commentsEnabled = true,
    this.mediaUrls = const [],
    this.mine = false,
  });
  final String id;
  final UserProfile author;
  final String body;
  final String? mediaUrl;
  final DateTime createdAt;
  final int likes;
  final int comments;
  final bool likedByMe;
  final bool commentsEnabled;
  final List<String> mediaUrls;
  final bool mine;
}

class GardenAlbumItem {
  const GardenAlbumItem({
    required this.id,
    required this.ownerId,
    required this.title,
    this.description = '',
    this.coverUrl,
    this.photoCount = 0,
    this.accessStatus,
    this.expiresAt,
  });
  final String id;
  final String ownerId;
  final String title;
  final String description;
  final String? coverUrl;
  final int photoCount;
  final String? accessStatus;
  final DateTime? expiresAt;
}

class GardenRequestItem {
  const GardenRequestItem({
    required this.id,
    required this.albumId,
    required this.requester,
    required this.status,
    this.requestedSeconds,
  });
  final String id;
  final String albumId;
  final UserProfile requester;
  final String status;
  final int? requestedSeconds;
}

class MapLovNotification {
  const MapLovNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.createdAt,
    required this.isRead,
    this.entityType,
    this.entityId,
    this.archived = false,
    this.data = const {},
  });
  final String id;
  final String title;
  final String body;
  final String kind;
  final DateTime createdAt;
  final bool isRead;
  final String? entityType;
  final String? entityId;
  final bool archived;
  final Map<String, dynamic> data;
  bool get isPlatinumIgnored => data['event'] == 'platinum_contact_ignored';
}

/// Single data gateway for the app. It uses PostgreSQL through Supabase when a
/// session is available and keeps the validated demo usable before deployment.
class MapLovRepository {
  MapLovRepository._();
  static final instance = MapLovRepository._();
  static const _discoveryCacheLifetime = Duration(seconds: 20);
  final Map<String, _DiscoveryCacheEntry> _discoveryCache = {};

  final _uuid = const Uuid();
  final List<MapLovPost> _demoPosts = [];
  final List<MapLovMessage> _demoMessages = [];
  final StreamController<List<MapLovMessage>> _demoMessageStream =
      StreamController<List<MapLovMessage>>.broadcast();
  final StreamController<List<MapLovNotification>> _demoNotificationStream =
      StreamController<List<MapLovNotification>>.broadcast();
  final StreamController<void> _messageCountRefresh =
      StreamController<void>.broadcast();
  final Set<String> _demoBlockedIds = {};
  final Set<String> _demoFriendIds = mockProfiles
      .take(1)
      .map((profile) => profile.id)
      .toSet();
  final Set<String> _demoOutgoingFriendRequestIds = {};
  final Set<String> _demoIncomingFriendRequestIds = {};
  final Set<String> _demoLikedIds = {};
  final Set<String> _demoReciprocalLikeIds = {mockProfiles.first.id};
  final Set<String> _demoPhotoLikedProfileIds = {};
  final Set<String> _demoSuperLikedPhotoIds = {};
  final Set<String> _demoReciprocalPhotoLikeIds = {mockProfiles.first.id};
  final Set<String> _demoReportedPhotoIds = {};
  final Set<String> _demoReadConversations = {};
  final Map<String, DateTime> _demoConversationClearedAt = {};
  final Set<String> _demoHiddenMessageIds = {};
  final List<MapLovNotification> _demoNotifications = [
    MapLovNotification(
      id: 'demo-notification-1',
      title: 'Welcome to MapLov',
      body: 'Complete your profile to improve your matches.',
      kind: 'system',
      createdAt: DateTime.now(),
      isRead: false,
    ),
  ];

  SupabaseClient? get _client => SupabaseConfig.client;

  String? get currentUserId => _client?.auth.currentUser?.id;
  bool get isLive => _client != null && currentUserId != null;

  Future<void> setPresence(bool online) async {
    if (!isLive) return;
    try {
      await _client!.rpc('set_my_presence', params: {'online': online});
    } on PostgrestException {
      // Compatibility fallback until the additive presence migration deploys.
      try {
        await _client!
            .from('profiles')
            .update({
              'last_active_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', currentUserId!);
      } catch (_) {
        // Presence is best effort and must never interrupt user actions.
      }
    } catch (_) {
      // Network transitions commonly happen while the app is backgrounded.
      // Presence is best effort and must not become an unhandled exception.
    }
  }

  Future<List<UserProfile>> discoverProfiles({
    String tab = 'Discover',
    DiscoveryFilters filters = const DiscoveryFilters(),
  }) async {
    if (!isLive) {
      if (_client != null) return const [];
      final profiles = mockProfiles.where((profile) {
        if (_demoBlockedIds.contains(profile.id)) return false;
        if (!_profileMatchesFilters(profile, filters)) return false;
        if (tab == 'Nearby' && profile.distanceKm > filters.distanceKm) {
          return false;
        }
        if (tab == 'Online' && !profile.isOnline) return false;
        if (tab == 'New' && !profile.isNew) return false;
        return true;
      }).toList()..sort(_compareDiscoverProfiles);
      return profiles;
    }

    final profiles = <UserProfile>[];
    Map<String, dynamic>? cursor;
    do {
      final page = await discoverProfilesPage(
        tab: tab,
        filters: filters,
        cursor: cursor,
        pageSize: 30,
      );
      profiles.addAll(page.profiles);
      cursor = page.nextCursor;
      if (!page.hasMore || profiles.length >= 100) break;
    } while (cursor != null);
    return profiles.take(100).toList(growable: false);
  }

  Future<DiscoveryPage> discoverProfilesPage({
    String tab = 'Discover',
    DiscoveryFilters filters = const DiscoveryFilters(),
    Map<String, dynamic>? cursor,
    int pageSize = 30,
    bool forceRefresh = false,
  }) async {
    final normalizedPageSize = pageSize.clamp(20, 40);
    if (!isLive) {
      if (_client != null) {
        return const DiscoveryPage(
          profiles: [],
          nextCursor: null,
          hasMore: false,
        );
      }
      final matching = mockProfiles.where((profile) {
        if (_demoBlockedIds.contains(profile.id)) return false;
        if (!_profileMatchesFilters(profile, filters)) return false;
        if (tab == 'Nearby' && profile.distanceKm > filters.distanceKm) {
          return false;
        }
        if (tab == 'Online' && !profile.isOnline) return false;
        if (tab == 'New' && !profile.isNew) return false;
        return true;
      }).toList()..sort(_compareDiscoverProfiles);
      final offset = (cursor?['demo_offset'] as num?)?.toInt() ?? 0;
      final end = (offset + normalizedPageSize).clamp(0, matching.length);
      final hasMore = end < matching.length;
      return DiscoveryPage(
        profiles: matching.sublist(offset.clamp(0, matching.length), end),
        nextCursor: hasMore ? {'demo_offset': end} : null,
        hasMore: hasMore,
      );
    }
    if (filters.genders.length != 1) {
      throw StateError('Choose exactly one gender before using Discover.');
    }

    final cacheKey = jsonEncode({
      'user': currentUserId,
      'tab': tab,
      'filters': filters.toDatabase(),
      'cursor': cursor,
      'page_size': normalizedPageSize,
    });
    final cached = _discoveryCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.createdAt) < _discoveryCacheLifetime) {
      return cached.page;
    }

    final raw =
        await _client!.rpc(
              'discover_profiles_page',
              params: {
                'tab_value': tab,
                'filters_value': filters.toDatabase(),
                'cursor_value': cursor,
                'page_size_value': normalizedPageSize,
              },
            )
            as List<dynamic>;
    final rows = raw.cast<Map<String, dynamic>>();
    final items = rows
        .map(
          (row) => Map<String, dynamic>.from(
            row['item'] as Map? ?? const <String, dynamic>{},
          ),
        )
        .toList(growable: false);
    final paths = <String>{};
    for (final item in items) {
      for (final key in const ['primary_photo', 'popular_photo']) {
        final photo = item[key] as Map?;
        final path = photo?['storage_path'] as String?;
        if (path?.isNotEmpty == true) paths.add(path!);
      }
    }
    final signedByPath = <String, String>{};
    if (paths.isNotEmpty) {
      final signed = await _client!.storage
          .from('profile-media')
          .createSignedUrlsResult(paths.toList(growable: false), 3600);
      for (final result in signed) {
        if (result case SignedUrlSuccess(:final path, :final signedUrl)) {
          signedByPath[path] = signedUrl;
        }
      }
    }
    final photoIds = <String>{};
    for (final item in items) {
      for (final key in const ['primary_photo', 'popular_photo']) {
        final photoId = (item[key] as Map?)?['id'] as String?;
        if (photoId != null) photoIds.add(photoId);
      }
    }
    final verifiedByPhotoId = <String, bool>{};
    if (photoIds.isNotEmpty) {
      final states = await _client!
          .from('profile_photos')
          .select('id, is_verified')
          .inFilter('id', photoIds.toList());
      for (final state in states) {
        verifiedByPhotoId[state['id'] as String] = state['is_verified'] == true;
      }
    }
    final faceVerifiedByProfileId = <String, bool>{};
    final profileIds = items
        .map((item) => item['id'] as String?)
        .whereType<String>()
        .toSet();
    if (profileIds.isNotEmpty) {
      final states = await _client!
          .from('profiles')
          .select('id, face_verified_at')
          .inFilter('id', profileIds.toList());
      for (final state in states) {
        faceVerifiedByProfileId[state['id'] as String] =
            state['face_verified_at'] != null;
      }
    }
    final profiles = items
        .map(
          (item) => _profileFromDiscoverItem(
            item,
            signedByPath,
            verifiedByPhotoId,
            faceVerifiedByProfileId,
          ),
        )
        .toList(growable: false);
    final hasMore = rows.firstOrNull?['has_more'] as bool? ?? false;
    final nextCursor = hasMore && rows.isNotEmpty
        ? Map<String, dynamic>.from(
            rows.last['item_cursor'] as Map? ?? const <String, dynamic>{},
          )
        : null;
    final page = DiscoveryPage(
      profiles: profiles,
      nextCursor: nextCursor?.isEmpty == true ? null : nextCursor,
      hasMore: hasMore && nextCursor?.isNotEmpty == true,
    );
    _discoveryCache[cacheKey] = _DiscoveryCacheEntry(page, DateTime.now());
    _discoveryCache.removeWhere(
      (_, value) =>
          DateTime.now().difference(value.createdAt) >= _discoveryCacheLifetime,
    );
    return page;
  }

  void clearDiscoveryCache() => _discoveryCache.clear();

  int _compareDiscoverProfiles(UserProfile a, UserProfile b) {
    if (a.isNew != b.isNew) return a.isNew ? -1 : 1;
    final engagement = b.engagementScore.compareTo(a.engagementScore);
    if (engagement != 0) return engagement;
    return b.compatibilityScore.compareTo(a.compatibilityScore);
  }

  bool _profileMatchesFilters(UserProfile profile, DiscoveryFilters filters) {
    if (!visibleInInternationalDiscovery(
      allowsInternationalDiscovery: profile.allowsInternationalDiscovery,
      isOwner: profile.id == currentUserId,
      locationMode: filters.locationMode,
    )) {
      return false;
    }
    if (profile.age < filters.minimumAge || profile.age > filters.maximumAge) {
      return false;
    }
    if (filters.requiredLocation &&
        filters.locationMode == 'near_me' &&
        !profile.isArrivingSoon &&
        profile.distanceKm > filters.distanceKm) {
      return false;
    }
    if (filters.genders.isNotEmpty &&
        !_matchesFilterValue(
          profile.gender,
          filters.genders,
          normalizeGender: true,
        )) {
      return false;
    }
    if (filters.requiredLocation &&
        filters.countries.isNotEmpty &&
        !filters.countries.any(
          (value) =>
              value.toLowerCase() ==
              (profile.isArrivingSoon
                      ? profile.arrivalCountry
                      : profile.country)
                  .toLowerCase(),
        )) {
      return false;
    }
    if (filters.requiredLocation &&
        filters.cities.isNotEmpty &&
        !filters.cities.any(
          (value) =>
              value.toLowerCase() ==
              (profile.isArrivingSoon ? profile.arrivalCity : profile.city)
                  .toLowerCase(),
        )) {
      return false;
    }
    if (filters.requiredLocation &&
        filters.regions.isNotEmpty &&
        !filters.regions.any(
          (value) =>
              value.toLowerCase() ==
              (profile.isArrivingSoon ? profile.arrivalRegion : profile.region)
                  .toLowerCase(),
        )) {
      return false;
    }
    if (filters.originCountries.isNotEmpty &&
        !filters.originCountries.any(
          (value) => value.toLowerCase() == profile.originCountry.toLowerCase(),
        )) {
      return false;
    }
    if (filters.originRegions.isNotEmpty &&
        !filters.originRegions.any(
          (value) => value.toLowerCase() == profile.originRegion.toLowerCase(),
        )) {
      return false;
    }
    if (filters.originCities.isNotEmpty &&
        !filters.originCities.any(
          (value) => value.toLowerCase() == profile.originCity.toLowerCase(),
        )) {
      return false;
    }
    if (filters.requiredLanguages &&
        filters.languages.isNotEmpty &&
        !filters.languages.any(
          (filter) => profile.languages.any(
            (value) =>
                _normalizedFilterValue(value) == _normalizedFilterValue(filter),
          ),
        )) {
      return false;
    }
    if (filters.requiredRelationshipGoal &&
        filters.relationshipGoals.isNotEmpty &&
        !filters.relationshipGoals.any(
          (goal) =>
              _normalizedRelationshipGoal(profile.relationshipGoal) ==
              _normalizedRelationshipGoal(goal),
        )) {
      return false;
    }
    if (filters.interestSlugs.isNotEmpty &&
        !filters.interestSlugs.any(
          (filter) => profile.interests.any(
            (value) =>
                _normalizedFilterValue(value) == _normalizedFilterValue(filter),
          ),
        )) {
      return false;
    }
    if (filters.religions.isNotEmpty &&
        !_matchesFilterValue(profile.religion, filters.religions)) {
      return false;
    }
    if (filters.bodyTypes.isNotEmpty &&
        !filters.bodyTypes.any(
          (filter) =>
              _normalizedBodyTypeValue(profile.bodyType) ==
              _normalizedBodyTypeValue(filter),
        )) {
      return false;
    }
    if (filters.eyeColors.isNotEmpty &&
        !_matchesFilterValue(profile.eyeColor, filters.eyeColors)) {
      return false;
    }
    if (filters.hairColors.isNotEmpty &&
        !_matchesFilterValue(profile.hairColor, filters.hairColors)) {
      return false;
    }
    if (filters.minimumHeightCm != null &&
        (profile.heightCm ?? 0) < filters.minimumHeightCm!) {
      return false;
    }
    if (filters.maximumHeightCm != null &&
        (profile.heightCm ?? 1000) > filters.maximumHeightCm!) {
      return false;
    }
    if (filters.childrenPreferences.isNotEmpty &&
        !_matchesFilterValue(
          profile.childrenPreference,
          filters.childrenPreferences,
        )) {
      return false;
    }
    if (filters.relationshipStatuses.isNotEmpty &&
        !_matchesFilterValue(
          profile.relationshipStatus,
          filters.relationshipStatuses,
        )) {
      return false;
    }
    if (filters.educationLevels.isNotEmpty &&
        !_matchesFilterValue(profile.educationLevel, filters.educationLevels)) {
      return false;
    }
    if (filters.beardStyles.isNotEmpty &&
        !_matchesFilterValue(profile.beardStyle, filters.beardStyles)) {
      return false;
    }
    if (filters.smokingStatuses.isNotEmpty &&
        !_matchesFilterValue(profile.smokingStatus, filters.smokingStatuses)) {
      return false;
    }
    if (filters.incomeLevels.isNotEmpty &&
        !_matchesFilterValue(profile.incomeLevel, filters.incomeLevels)) {
      return false;
    }
    if (filters.professionCategories.isNotEmpty &&
        !filters.professionCategories.any(
          (category) =>
              _professionMatchesCategory(profile.profession, category),
        )) {
      return false;
    }
    if (filters.photoVerifiedOnly && !profile.isPhotoVerified) return false;
    if (filters.verifiedOnly && !profile.isVerified) return false;
    if (filters.activeTodayOnly &&
        (profile.lastActiveAt == null ||
            DateTime.now().difference(profile.lastActiveAt!).inHours > 24)) {
      return false;
    }
    return true;
  }

  bool _matchesFilterValue(
    String value,
    List<String> filters, {
    bool normalizeGender = false,
  }) {
    final normalizedValue = normalizeGender
        ? _normalizedGender(value)
        : _normalizedFilterValue(value);
    return filters.any((filter) {
      final normalizedFilter = normalizeGender
          ? _normalizedGender(filter)
          : _normalizedFilterValue(filter);
      return normalizedValue == normalizedFilter;
    });
  }

  String _normalizedGender(String value) {
    return switch (_normalizedFilterValue(value)) {
      'women' || 'woman' => 'woman',
      'men' || 'man' => 'man',
      final normalized => normalized,
    };
  }

  String _normalizedRelationshipGoal(String value) =>
      switch (_normalizedFilterValue(value)) {
        'long-term relationship' => 'long-term',
        final normalized => normalized,
      };

  String _normalizedFilterValue(String value) => value.trim().toLowerCase();

  String _normalizedBodyTypeValue(String value) {
    return switch (_normalizedFilterValue(
      value,
    ).replaceAll('-', '_').replaceAll(' ', '_')) {
      'lean_/_toned' || 'toned' => 'toned',
      'average' || 'fit' => 'fit',
      'muscular_/_built' || 'muscular' => 'muscular',
      'stocky' || 'robust' => 'robust',
      'curvy' || 'round' => 'round',
      'full_figured' || 'plus_size' || 'very_round' => 'very_round',
      final normalized => normalized,
    };
  }

  bool _professionMatchesCategory(String profession, String category) {
    final value = _normalizedFilterValue(profession);
    final keywords = switch (_normalizedFilterValue(category)) {
      'technology' => const [
        'engineer',
        'developer',
        'software',
        'technology',
        'data',
        'product',
        'it ',
      ],
      'healthcare' => const ['doctor', 'nurse', 'medical', 'health', 'pharmac'],
      'education' => const ['teacher', 'professor', 'educat', 'school'],
      'business' => const [
        'business',
        'manager',
        'finance',
        'account',
        'marketing',
        'sales',
      ],
      'arts' => const [
        'artist',
        'designer',
        'music',
        'writer',
        'photograph',
        'creative',
      ],
      _ => [category.toLowerCase()],
    };
    return keywords.any(value.contains);
  }

  Future<UserProfile> _enrichCompatibility(UserProfile profile) async {
    if (!isLive) return profile;
    final row = await _client!
        .from('compatibility_scores')
        .select('score, breakdown')
        .eq('user_id', currentUserId!)
        .eq('candidate_id', profile.id)
        .maybeSingle();
    final liked = await _client!
        .from('profile_likes')
        .select('liked_id')
        .eq('liker_id', currentUserId!)
        .eq('liked_id', profile.id)
        .maybeSingle();
    return _copyProfile(
      profile,
      compatibilityScore: row?['score'] as int? ?? profile.compatibilityScore,
      compatibilityBreakdown: Map<String, dynamic>.from(
        row?['breakdown'] as Map? ?? const {},
      ),
      likedByMe: liked != null,
    );
  }

  Future<UserProfile?> getProfile(String id) async {
    if (!isLive) {
      if (_client != null) return null;
      return mockProfiles.where((profile) => profile.id == id).firstOrNull;
    }
    final row = await _client!
        .from('profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : _profileFromRow(row);
  }

  Future<UserProfile?> _conversationPartner(String id) async {
    final visible = await getProfile(id);
    if (visible != null || !isLive) return visible;
    final summary = await _client!.rpc(
      'conversation_partner_summary',
      params: {'target_user': id},
    );
    if (summary is! Map) return null;
    return UserProfile(
      id: id,
      name: summary['first_name'] as String? ?? 'MapLov member',
      age: 18,
      city: summary['city'] as String? ?? '',
      country: summary['country_name'] as String? ?? '',
      compatibilityScore: 0,
      imagePath: '',
      photoDisplayStyle: PhotoDisplayStyle.profileDetails,
      isOnline: false,
    );
  }

  Future<UserProfile> discoverProfileDetails(UserProfile summary) async {
    if (!isLive) return summary;
    if (AuthService.instance.needsEmailVerificationReminder) {
      return summary;
    }
    final full = await getProfile(summary.id);
    if (full == null) return summary;
    return _copyProfile(
      full,
      compatibilityScore: summary.compatibilityScore,
      compatibilityBreakdown: summary.compatibilityBreakdown,
      likedByMe: summary.likedByMe,
      distanceKm: summary.distanceKm,
      arrivalCountry: summary.arrivalCountry,
      arrivalRegion: summary.arrivalRegion,
      arrivalCity: summary.arrivalCity,
      arrivalMonth: summary.arrivalMonth,
    );
  }

  Future<void> saveMyProfile(Map<String, Object?> values) async {
    if (!isLive) return;
    final editableValues = Map<String, Object?>.from(values)
      ..remove('profile_completed_at')
      ..remove('is_discoverable');
    await _client!
        .from('profiles')
        .update(editableValues)
        .eq('id', currentUserId!);
    await completeProfileIfReady();
  }

  Future<void> setInternationalDiscovery(bool allow) async {
    if (!isLive) return;
    await _client!
        .from('profiles')
        .update({'allow_international_discovery': allow})
        .eq('id', currentUserId!);
  }

  Future<void> setDiscoverable(bool discoverable) async {
    if (!isLive) return;
    await _client!
        .from('profiles')
        .update({'is_discoverable': discoverable})
        .eq('id', currentUserId!);
    clearDiscoveryCache();
  }

  Future<void> setOriginProfileVisibility(bool visible) async {
    if (!isLive) return;
    await _client!
        .from('profiles')
        .update({'show_origin_on_profile': visible})
        .eq('id', currentUserId!);
  }

  Future<bool> completeProfileIfReady() async {
    if (!isLive) return true;
    final profile = await myProfileDetails();
    final photos = await _client!
        .from('profile_photos')
        .select('id, is_verified, verification_method')
        .eq('user_id', currentUserId!)
        .eq('moderation_status', 'visible')
        .eq('is_primary', true)
        .limit(1);
    final hasReferenceSelfie = await hasFaceReference();
    final hasAccountChecks = photos.any(
      (photo) => photo['verification_method'] == 'account_checks',
    );
    final ready =
        profile?['first_name'] != null &&
        profile?['date_of_birth'] != null &&
        profile?['gender'] != null &&
        profile?['city'] != null &&
        profile?['country_name'] != null &&
        profile?['residence_region'] != null &&
        profile?['origin_country_name'] != null &&
        profile?['origin_region'] != null &&
        profile?['origin_city'] != null &&
        (profile?['spoken_languages'] as List?)?.isNotEmpty == true &&
        photos.any(
          (photo) =>
              (hasReferenceSelfie && photo['is_verified'] == true) ||
              (hasAccountChecks &&
                  photo['verification_method'] == 'account_checks'),
        );
    if (ready && profile?['profile_completed_at'] == null) {
      await _client!
          .from('profiles')
          .update({
            'profile_completed_at': DateTime.now().toUtc().toIso8601String(),
            'is_discoverable': true,
          })
          .eq('id', currentUserId!);
    } else if (!ready) {
      await _client!
          .from('profiles')
          .update({'profile_completed_at': null, 'is_discoverable': false})
          .eq('id', currentUserId!);
    }
    return ready;
  }

  Future<bool> hasAcceptedPrimaryPhoto() async {
    if (!isLive) return true;
    final rows = await _client!
        .from('profile_photos')
        .select('id')
        .eq('user_id', currentUserId!)
        .eq('is_primary', true)
        .eq('moderation_status', 'visible')
        .limit(1);
    return rows.isNotEmpty;
  }

  Future<Map<String, dynamic>?> myProfileDetails() async {
    if (!isLive) return null;
    return _client!
        .from('profiles')
        .select()
        .eq('id', currentUserId!)
        .maybeSingle();
  }

  Future<List<Map<String, dynamic>>> myUpcomingArrivals() async {
    if (!isLive) return const [];
    try {
      final rows = await _client!
          .from('upcoming_arrival_destinations')
          .select()
          .eq('user_id', currentUserId!)
          .order('created_at');
      return rows.cast<Map<String, dynamic>>();
    } on PostgrestException catch (error) {
      if (error.code == '42P01') return const [];
      rethrow;
    }
  }

  Future<void> saveUpcomingArrival({
    String? id,
    required String country,
    String? region,
    String? city,
    DateTime? arrivalMonth,
    bool isActive = true,
  }) async {
    if (!isLive) return;
    final month = arrivalMonth == null
        ? null
        : DateTime(arrivalMonth.year, arrivalMonth.month, 1);
    await _client!.rpc(
      'save_my_upcoming_arrival',
      params: {
        'destination_id_value': id,
        'country_name_value': country,
        'region_name_value': region,
        'city_name_value': city,
        'arrival_month_value': month?.toIso8601String().split('T').first,
        'is_active_value': isActive,
      },
    );
  }

  Future<void> deleteUpcomingArrival(String id) async {
    if (!isLive) return;
    await _client!.rpc(
      'delete_my_upcoming_arrival',
      params: {'destination_id_value': id},
    );
  }

  Future<void> savePreferences(DiscoveryFilters filters) async {
    if (!isLive) return;
    if (filters.genders.length != 1) {
      throw StateError('Choose exactly one gender.');
    }
    await _client!.from('dating_preferences').upsert({
      'user_id': currentUserId!,
      ...filters.toDatabase(),
      'required_genders': true,
    });
    clearDiscoveryCache();
  }

  Future<DiscoveryFilters> myPreferences() async {
    if (!isLive) return const DiscoveryFilters();
    final row = await _client!
        .from('dating_preferences')
        .select()
        .eq('user_id', currentUserId!)
        .maybeSingle();
    return row == null
        ? const DiscoveryFilters()
        : DiscoveryFilters.fromDatabase(row);
  }

  Future<ProfileLikeResult> toggleProfileLike(String profileId) async {
    if (!isLive) {
      final liked = _demoLikedIds.add(profileId);
      if (!liked) _demoLikedIds.remove(profileId);
      final profile = mockProfiles
          .where((item) => item.id == profileId)
          .firstOrNull;
      return ProfileLikeResult(
        liked: liked,
        matched:
            liked &&
            (_demoReciprocalLikeIds.contains(profileId) ||
                (profile?.compatibilityScore ?? 0) > 80),
      );
    }
    final existing = await _client!
        .from('profile_likes')
        .select('liked_id')
        .eq('liker_id', currentUserId!)
        .eq('liked_id', profileId)
        .maybeSingle();
    if (existing != null) {
      await _client!
          .from('profile_likes')
          .delete()
          .eq('liker_id', currentUserId!)
          .eq('liked_id', profileId);
      clearDiscoveryCache();
      return const ProfileLikeResult(liked: false, matched: false);
    }
    final wasMatched = await _hasMatchWith(profileId);
    await _client!.from('profile_likes').insert({
      'liker_id': currentUserId!,
      'liked_id': profileId,
    });
    clearDiscoveryCache();
    final isMatched = await _hasMatchWith(profileId);
    return ProfileLikeResult(liked: true, matched: !wasMatched && isMatched);
  }

  Future<String?> rewindLastProfileLike() async {
    if (!isLive) {
      if (_demoLikedIds.isEmpty) return null;
      final profileId = _demoLikedIds.last;
      _demoLikedIds.remove(profileId);
      return profileId;
    }
    final result = await _client!.rpc('rewind_my_last_profile_like');
    clearDiscoveryCache();
    return result as String?;
  }

  Future<bool> _hasMatchWith(String profileId) async {
    if (!isLive) {
      final profile = mockProfiles
          .where((item) => item.id == profileId)
          .firstOrNull;
      return (_demoLikedIds.contains(profileId) &&
              (_demoReciprocalLikeIds.contains(profileId) ||
                  (profile?.compatibilityScore ?? 0) > 80)) ||
          (_demoPhotoLikedProfileIds.contains(profileId) &&
              _demoReciprocalPhotoLikeIds.contains(profileId));
    }
    final match = await _client!
        .from('matches')
        .select('id')
        .or(
          'and(user_a.eq.$currentUserId,user_b.eq.$profileId),and(user_a.eq.$profileId,user_b.eq.$currentUserId)',
        )
        .maybeSingle();
    return match != null;
  }

  Future<List<UserProfile>> profilesWhoLikedMe() async {
    if (!isLive) {
      return _demoReciprocalLikeIds
          .where((id) => !_demoLikedIds.contains(id))
          .map((id) => mockProfiles.where((p) => p.id == id).firstOrNull)
          .whereType<UserProfile>()
          .toList();
    }
    final incoming = await _client!
        .from('profile_likes')
        .select('liker_id, created_at, priority_rank')
        .eq('liked_id', currentUserId!)
        .order('priority_rank', ascending: false)
        .order('created_at', ascending: false);
    final outgoing = await _client!
        .from('profile_likes')
        .select('liked_id')
        .eq('liker_id', currentUserId!);
    final alreadyLiked = outgoing
        .map((row) => row['liked_id'] as String)
        .toSet();
    final profiles = <UserProfile>[];
    for (final row in incoming) {
      final likerId = row['liker_id'] as String;
      if (alreadyLiked.contains(likerId)) continue;
      final profile = await getProfile(likerId);
      if (profile != null) {
        profiles.add(await _enrichCompatibility(profile));
      }
    }
    return profiles;
  }

  Future<List<MatchItem>> myMatches() async {
    if (!isLive) {
      final candidateIds = {..._demoLikedIds, ..._demoPhotoLikedProfileIds};
      final profiles = candidateIds
          .where((id) {
            final profile = mockProfiles
                .where((item) => item.id == id)
                .firstOrNull;
            return (_demoLikedIds.contains(id) &&
                    (_demoReciprocalLikeIds.contains(id) ||
                        (profile?.compatibilityScore ?? 0) > 80)) ||
                (_demoPhotoLikedProfileIds.contains(id) &&
                    _demoReciprocalPhotoLikeIds.contains(id));
          })
          .map((id) => mockProfiles.where((p) => p.id == id).firstOrNull)
          .whereType<UserProfile>();
      final source = profiles.isEmpty ? mockProfiles.take(3) : profiles;
      return source
          .map(
            (profile) => MatchItem(
              id: 'demo-match-${profile.id}',
              profile: profile,
              // Demo fixtures must stay deterministic for screenshots and
              // offline previews. Live matches keep their database timestamp.
              date: DateTime.utc(2026, 8, 4),
            ),
          )
          .toList();
    }
    final rows = await _client!
        .from('matches')
        .select()
        .or('user_a.eq.$currentUserId,user_b.eq.$currentUserId')
        .order('matched_at', ascending: false);
    final result = <MatchItem>[];
    for (final row in rows) {
      final otherId = row['user_a'] == currentUserId
          ? row['user_b'] as String
          : row['user_a'] as String;
      final profile = await getProfile(otherId);
      if (profile != null) {
        result.add(
          MatchItem(
            id: row['id'] as String,
            profile: await _enrichCompatibility(profile),
            date: DateTime.parse(row['matched_at'] as String),
          ),
        );
      }
    }
    return result;
  }

  Future<UserProfile?> resolveMatchPartner(UserProfile? suggested) async {
    if (!isLive) return suggested ?? demoProfileOrUnavailable;
    final me = currentUserId;
    if (me == null) return null;

    if (suggested != null && suggested.id.isNotEmpty && suggested.id != me) {
      final refreshed = await getProfile(suggested.id);
      if (refreshed != null) return refreshed;
    }

    final rows = await _client!
        .from('matches')
        .select('user_a, user_b, matched_at')
        .or('user_a.eq.$me,user_b.eq.$me')
        .order('matched_at', ascending: false)
        .limit(10);
    for (final row in rows) {
      final userA = row['user_a'] as String;
      final userB = row['user_b'] as String;
      final otherId = userA == me ? userB : userA;
      if (otherId == me) continue;
      final profile = await getProfile(otherId);
      if (profile != null) return profile;
    }
    return null;
  }

  Future<void> updateLocation({
    required double latitude,
    required double longitude,
    double? accuracy,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'update_my_location',
      params: {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_meters': accuracy,
      },
    );
  }

  Future<void> syncResidenceFromLocation({
    required String country,
    required String countryCode,
    required String region,
    required String city,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'sync_my_residence_from_location',
      params: {
        'detected_country': country,
        'detected_country_code': countryCode,
        'detected_region': region,
        'detected_city': city,
      },
    );
  }

  Future<void> updateResidenceGeographyIds({
    required String? countryId,
    required String? regionId,
    required String? cityId,
  }) async {
    if (!isLive) return;
    await _client!
        .from('profiles')
        .update({
          'residence_country_id': countryId,
          'residence_region_id': regionId,
          'residence_city_id': cityId,
        })
        .eq('id', currentUserId!);
  }

  Future<String?> uploadProfilePhoto({
    required Uint8List bytes,
    required String extension,
    bool withoutBiometrics = false,
  }) async {
    _validateMedia(
      bytes,
      extension,
      allowed: const {'jpg', 'jpeg', 'png'},
      maxBytes: 5 * 1024 * 1024,
    );
    if (!isLive) return null;
    final userId = currentUserId!;
    final path = '$userId/${_uuid.v4()}.$extension';
    await _client!.storage
        .from('profile-media-pending')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _faceImageContentType(extension),
          ),
        );
    try {
      final result = withoutBiometrics
          ? await _invokeAccountPhotoVerification(storagePath: path)
          : await _invokeFaceVerification(action: 'verify', storagePath: path);
      final photoId = result['photoId'] as String?;
      await completeProfileIfReady();
      return photoId;
    } catch (_) {
      // The server normally removes rejected and failed pending uploads. A
      // daily backend cleanup handles uploads left by network interruption.
      rethrow;
    }
  }

  Future<bool> hasFaceReference() async {
    if (!isLive) return true;
    final result = await _client!.rpc('has_my_face_reference');
    return result == true;
  }

  Future<bool> hasAccountVerification() async {
    if (!isLive) return true;
    final result = await _client!.rpc('has_my_optional_photo_eligibility');
    return result == true;
  }

  Future<bool> isProfileSelfieRequired() async {
    if (!isLive) return false;
    final result = await _client!.rpc('is_profile_selfie_required');
    return result == true;
  }

  Future<bool> verifyQuebecResidence() async {
    if (!isLive) return true;
    try {
      final response = await _client!.functions.invoke(
        'verify-quebec-residence',
        body: const <String, Object>{},
      );
      final data = response.data;
      return data is Map && data['eligible'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _invokeAccountPhotoVerification({
    required String storagePath,
  }) async {
    try {
      final response = await _client!.functions.invoke(
        'verify-account-photo',
        body: {'storagePath': storagePath},
      );
      return Map<String, dynamic>.from(response.data as Map? ?? const {});
    } on FunctionException catch (error) {
      final details = error.details;
      Map<String, dynamic> body = const {};
      if (details is Map) {
        body = Map<String, dynamic>.from(details);
      } else if (details is String && details.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(details);
          if (decoded is Map) body = Map<String, dynamic>.from(decoded);
        } on FormatException {
          // Keep the stable message when a proxy responds with plain text.
        }
      }
      throw StateError(
        body['message'] as String? ??
            'Account photo verification is unavailable. Try again.',
      );
    }
  }

  Future<void> enrollFaceReference({
    required Uint8List bytes,
    required String extension,
  }) => _submitFaceReference(
    bytes: bytes,
    extension: extension,
    action: 'enroll',
  );

  Future<void> verifyExistingProfilePhoto({
    required Uint8List bytes,
    required String extension,
  }) => _submitFaceReference(
    bytes: bytes,
    extension: extension,
    action: 'upgrade',
  );

  Future<void> _submitFaceReference({
    required Uint8List bytes,
    required String extension,
    required String action,
  }) async {
    _validateMedia(
      bytes,
      extension,
      allowed: const {'jpg', 'jpeg', 'png'},
      maxBytes: 5 * 1024 * 1024,
    );
    if (!isLive) return;
    final userId = currentUserId!;
    final path = '$userId/${_uuid.v4()}.$extension';
    await _client!.storage
        .from('identity-selfies')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _faceImageContentType(extension),
          ),
        );
    try {
      await _invokeFaceVerification(
        action: action,
        storagePath: path,
        consentVersion: 'face-verification-v3-global-dedup',
      );
    } catch (_) {
      // A browser can fail before the Edge Function receives the request
      // (for example during CORS preflight). Remove the sensitive upload from
      // the client as a best-effort fallback; server cleanup remains active.
      try {
        await _client!.storage.from('identity-selfies').remove([path]);
      } catch (_) {
        // The server may already have removed the object.
      }
      rethrow;
    }
  }

  String _faceImageContentType(String extension) =>
      extension.toLowerCase() == 'png' ? 'image/png' : 'image/jpeg';

  Future<Map<String, dynamic>> _invokeFaceVerification({
    required String action,
    required String storagePath,
    String? consentVersion,
  }) async {
    try {
      final response = await _client!.functions.invoke(
        'verify-profile-photo',
        body: {
          'action': action,
          'storagePath': storagePath,
          'consentVersion': ?consentVersion,
        },
      );
      return Map<String, dynamic>.from(response.data as Map? ?? const {});
    } on FunctionException catch (error) {
      final details = error.details;
      Map<String, dynamic> body = const {};
      if (details is Map) {
        body = Map<String, dynamic>.from(details);
      } else if (details is String && details.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(details);
          if (decoded is Map) body = Map<String, dynamic>.from(decoded);
        } on FormatException {
          // Keep the stable client error when an intermediary returns text.
        }
      }
      throw FaceVerificationException(
        body['code'] as String? ?? 'face_verification_failed',
        body['message'] as String? ??
            'The face verification service is unavailable.',
        rejectedPhotoIds: List<String>.from(
          body['rejectedPhotoIds'] as List? ?? const [],
        ),
      );
    }
  }

  Future<List<Map<String, dynamic>>> myPhotos() async {
    if (!isLive) {
      return mockProfiles.indexed
          .map(
            (entry) => {
              'id': entry.$2.id,
              'url': entry.$2.imagePath,
              'storage_path': entry.$2.imagePath,
              'is_primary': entry.$1 == 0,
              'display_order': entry.$1,
              'moderation_status': 'visible',
            },
          )
          .toList();
    }
    final rows = await _client!
        .from('profile_photos')
        .select()
        .eq('user_id', currentUserId!)
        .order('display_order');
    return Future.wait(
      rows.map((row) async {
        final result = Map<String, dynamic>.from(row);
        result['url'] = await _signedUrl(
          'profile-media',
          row['storage_path'] as String,
        );
        return result;
      }),
    );
  }

  Future<int> myPhotoCount() async => (await myPhotos())
      .where((photo) => photo['moderation_status'] == 'visible')
      .length;

  Future<bool> deleteProfilePhoto(Map<String, dynamic> photo) async {
    if (!isLive) return true;
    final photos = await _client!
        .from('profile_photos')
        .select('id, is_primary, moderation_status')
        .eq('user_id', currentUserId!)
        .order('display_order');
    final underReview = photo['moderation_status'] == 'under_review';
    if (photos.length <= 1 && !underReview) return false;
    final wasPrimary = photo['is_primary'] == true;
    await _client!.from('profile_photos').delete().eq('id', photo['id']);
    await _client!.storage.from('profile-media').remove([
      photo['storage_path'] as String,
    ]);
    if (wasPrimary) {
      final remaining = await _client!
          .from('profile_photos')
          .select('id')
          .eq('user_id', currentUserId!)
          .order('display_order')
          .limit(1);
      if (remaining.isNotEmpty) {
        await setPrimaryPhoto(remaining.first['id'] as String);
      }
    }
    await completeProfileIfReady();
    return true;
  }

  Future<void> setPrimaryPhoto(String photoId) async {
    if (!isLive) return;
    await _client!.rpc(
      'set_my_primary_photo',
      params: {'photo_id_value': photoId},
    );
  }

  Future<void> reorderProfilePhotos(List<Map<String, dynamic>> photos) async {
    if (!isLive) return;
    // Move through temporary values first to preserve the unique order index.
    for (var index = 0; index < photos.length; index++) {
      await _client!
          .from('profile_photos')
          .update({'display_order': index + 1000})
          .eq('id', photos[index]['id']);
    }
    for (var index = 0; index < photos.length; index++) {
      await _client!
          .from('profile_photos')
          .update({'display_order': index})
          .eq('id', photos[index]['id']);
    }
  }

  Future<ProfileLikeResult> togglePhotoLike(
    String photoId, {
    required String profileId,
    required bool currentlyLiked,
  }) async {
    if (!isLive) {
      final liked = !currentlyLiked;
      if (liked) {
        _demoPhotoLikedProfileIds.add(profileId);
      } else {
        _demoPhotoLikedProfileIds.remove(profileId);
      }
      return ProfileLikeResult(
        liked: liked,
        matched: liked && _demoReciprocalPhotoLikeIds.contains(profileId),
      );
    }
    final existing = await _client!
        .from('photo_likes')
        .select('photo_id')
        .eq('photo_id', photoId)
        .eq('user_id', currentUserId!)
        .maybeSingle();
    if (existing != null) {
      await _client!
          .from('photo_likes')
          .delete()
          .eq('photo_id', photoId)
          .eq('user_id', currentUserId!);
      return const ProfileLikeResult(liked: false, matched: false);
    }
    final wasMatched = await _hasMatchWith(profileId);
    try {
      await _client!.from('photo_likes').insert({
        'photo_id': photoId,
        'user_id': currentUserId!,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      // A stale local reaction state must behave like a toggle, not expose a
      // database constraint error to the user.
      await _client!
          .from('photo_likes')
          .delete()
          .eq('photo_id', photoId)
          .eq('user_id', currentUserId!);
      return const ProfileLikeResult(liked: false, matched: false);
    }
    final isMatched = await _hasMatchWith(profileId);
    return ProfileLikeResult(liked: true, matched: !wasMatched && isMatched);
  }

  Future<bool> togglePhotoSuperLike(
    String photoId, {
    required bool currentlySuperLiked,
  }) async {
    if (!isLive) {
      if (currentlySuperLiked) {
        _demoSuperLikedPhotoIds.remove(photoId);
        return false;
      }
      _demoSuperLikedPhotoIds.add(photoId);
      return true;
    }
    final result = await _client!.rpc(
      'toggle_my_photo_super_like',
      params: {'target_photo': photoId},
    );
    final rows = List<Map<String, dynamic>>.from(result as List);
    if (rows.isEmpty) throw StateError('Unable to update this Super Like.');
    return rows.first['super_liked'] as bool? ?? false;
  }

  Future<String> submitSupportRequest({
    required String subject,
    required String description,
  }) async {
    if (!isLive) return 'demo-support-request';
    final result = await _client!.rpc(
      'submit_my_support_request',
      params: {'subject_value': subject, 'description_value': description},
    );
    return result as String;
  }

  Future<PhotoReactionState> photoReactionState(List<String> photoIds) async {
    if (photoIds.isEmpty || !isLive) return const PhotoReactionState();
    final likes = await _client!
        .from('photo_likes')
        .select('photo_id')
        .eq('user_id', currentUserId!)
        .inFilter('photo_id', photoIds);
    final superLikes = await _client!
        .from('photo_super_likes')
        .select('photo_id')
        .eq('user_id', currentUserId!)
        .inFilter('photo_id', photoIds);
    return PhotoReactionState(
      likedPhotoIds: likes.map((row) => row['photo_id'] as String).toSet(),
      superLikedPhotoIds: superLikes
          .map((row) => row['photo_id'] as String)
          .toSet(),
    );
  }

  Future<String?> profilePhotoId(String profileId, int index) async {
    if (!isLive) return 'demo-photo-$profileId-$index';
    final rows = await _client!
        .from('profile_photos')
        .select('id')
        .eq('user_id', profileId)
        .eq('moderation_status', 'visible')
        .order('is_primary', ascending: false)
        .order('display_order');
    if (index < 0 || index >= rows.length) return null;
    return rows[index]['id'] as String?;
  }

  Future<List<Map<String, String>>> photoComments(String photoId) async {
    if (!isLive) {
      return const [
        {'author': 'Jamie', 'body': 'This is such a beautiful photo!'},
        {'author': 'Taylor', 'body': 'The sunset looks incredible ✨'},
      ];
    }
    final rows = await _client!
        .from('photo_comments')
        .select()
        .eq('photo_id', photoId)
        .isFilter('deleted_at', null)
        .order('created_at');
    final result = <Map<String, String>>[];
    for (final row in rows) {
      final author = await getProfile(row['author_id'] as String);
      result.add({
        'author': author?.name ?? 'MapLov member',
        'body': row['body'] as String,
      });
    }
    return result;
  }

  Future<void> addPhotoComment(String photoId, String body) async {
    if (!isLive || body.trim().isEmpty) return;
    await _client!.from('photo_comments').insert({
      'photo_id': photoId,
      'author_id': currentUserId!,
      'body': body.trim(),
    });
  }

  Future<List<FriendshipItem>> friendships({String? status}) async {
    if (!isLive) {
      final accepted = _demoFriendIds.map(
        (id) => FriendshipItem(
          id: id,
          profile:
              mockProfiles.where((profile) => profile.id == id).firstOrNull ??
              demoProfileOrUnavailable,
          status: 'accepted',
          sentByMe: false,
        ),
      );
      final outgoing = _demoOutgoingFriendRequestIds.map(
        (id) => FriendshipItem(
          id: id,
          profile:
              mockProfiles.where((profile) => profile.id == id).firstOrNull ??
              demoProfileOrUnavailable,
          status: 'pending',
          sentByMe: true,
        ),
      );
      final incoming = _demoIncomingFriendRequestIds.map(
        (id) => FriendshipItem(
          id: id,
          profile:
              mockProfiles.where((profile) => profile.id == id).firstOrNull ??
              demoProfileOrUnavailable,
          status: 'pending',
          sentByMe: false,
        ),
      );
      final all = [...accepted, ...outgoing, ...incoming];
      return status == null
          ? all
          : all.where((item) => item.status == status).toList();
    }
    var query = _client!.from('friendships').select();
    if (status != null) query = query.eq('status', status);
    final rows = await query.order('updated_at', ascending: false);
    final items = await _mapInBatches(rows.cast<Map<String, dynamic>>(), (
      row,
    ) async {
      final sentByMe = row['requester_id'] == currentUserId;
      final otherId =
          (sentByMe ? row['addressee_id'] : row['requester_id']) as String;
      final profile = await getProfile(otherId);
      if (profile == null) return null;
      return FriendshipItem(
        id: row['id'] as String,
        profile: profile,
        status: row['status'] as String,
        sentByMe: sentByMe,
      );
    });
    return items.whereType<FriendshipItem>().toList();
  }

  Future<FriendSuggestionsPage> friendSuggestions({int offset = 0}) async {
    const pageSize = 30;
    if (!isLive) {
      if (_client != null) {
        return const FriendSuggestionsPage(
          items: [],
          nextOffset: 0,
          hasMore: false,
        );
      }
      final suggestions = mockProfiles
          .where(
            (profile) =>
                !_demoBlockedIds.contains(profile.id) &&
                !_demoFriendIds.contains(profile.id) &&
                profile.distanceKm <= 100 &&
                profile.compatibilityScore >= 60,
          )
          .toList(growable: false);
      final page = suggestions.skip(offset).take(pageSize).toList();
      return FriendSuggestionsPage(
        items: page
            .map(
              (profile) => FriendSuggestion(
                profile: profile,
                compatibilityScore: profile.compatibilityScore,
                visitedProfile: false,
                likedContent: false,
                commentedContent: false,
                sentMessage: false,
                friendshipStatus:
                    _demoOutgoingFriendRequestIds.contains(profile.id)
                    ? 'pending'
                    : null,
                requestSentByMe: true,
              ),
            )
            .toList(growable: false),
        nextOffset: offset + page.length,
        hasMore: offset + page.length < suggestions.length,
      );
    }

    final raw =
        await _client!.rpc(
              'add_friend_suggestions',
              params: {'limit_value': pageSize + 1, 'offset_value': offset},
            )
            as List<dynamic>;
    final rows = raw
        .take(pageSize)
        .map((value) => Map<String, dynamic>.from(value as Map))
        .toList(growable: false);
    final hydrated = await _mapInBatches(rows, (row) async {
      if (row['visitor_only_locked'] == true) {
        return const FriendSuggestion(
          profile: null,
          compatibilityScore: 0,
          visitedProfile: false,
          likedContent: false,
          commentedContent: false,
          sentMessage: false,
          visitorOnlyLocked: true,
        );
      }
      final profile = await getProfile(row['candidate_id'] as String);
      if (profile == null) return null;
      final score = (row['compatibility_score'] as num?)?.toInt() ?? 0;
      return FriendSuggestion(
        profile: _copyProfile(profile, compatibilityScore: score),
        compatibilityScore: score,
        visitedProfile: row['visited_profile'] == true,
        likedContent: row['liked_content'] == true,
        commentedContent: row['commented_content'] == true,
        sentMessage: row['sent_message'] == true,
        friendshipId: row['friendship_id'] as String?,
        friendshipStatus: row['friendship_status'] as String?,
        requestSentByMe: row['request_sent_by_me'] == true,
      );
    });
    return FriendSuggestionsPage(
      items: hydrated.whereType<FriendSuggestion>().toList(growable: false),
      nextOffset: offset + rows.length,
      hasMore: raw.length > pageSize,
    );
  }

  Future<void> sendFriendRequest(String userId) async {
    if (!isLive) {
      if (!_demoFriendIds.contains(userId) &&
          !_demoIncomingFriendRequestIds.contains(userId)) {
        _demoOutgoingFriendRequestIds.add(userId);
      }
      return;
    }
    await _client!.from('friendships').insert({
      'requester_id': currentUserId!,
      'addressee_id': userId,
    });
  }

  Future<void> respondToFriendRequest(String id, bool accept) async {
    if (!isLive) {
      if (_demoIncomingFriendRequestIds.remove(id) && accept) {
        _demoFriendIds.add(id);
      }
      return;
    }
    await _client!
        .from('friendships')
        .update({
          'status': accept ? 'accepted' : 'declined',
          'responded_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('addressee_id', currentUserId!);
  }

  Future<void> removeFriendship(String id, {bool cancel = false}) async {
    if (!isLive) {
      if (cancel) {
        _demoOutgoingFriendRequestIds.remove(id);
      } else {
        _demoFriendIds.remove(id);
        _demoIncomingFriendRequestIds.remove(id);
      }
      return;
    }
    if (cancel) {
      await _client!
          .from('friendships')
          .update({'status': 'cancelled'})
          .eq('id', id);
    } else {
      await _client!.from('friendships').delete().eq('id', id);
    }
  }

  Future<FriendshipItem?> friendshipWith(
    String userId, {
    UserProfile? profile,
  }) async {
    if (!isLive) {
      final resolvedProfile =
          profile ??
          mockProfiles
              .where((candidate) => candidate.id == userId)
              .firstOrNull ??
          demoProfileOrUnavailable;
      if (_demoFriendIds.contains(userId)) {
        return FriendshipItem(
          id: userId,
          profile: resolvedProfile,
          status: 'accepted',
          sentByMe: false,
        );
      }
      if (_demoOutgoingFriendRequestIds.contains(userId)) {
        return FriendshipItem(
          id: userId,
          profile: resolvedProfile,
          status: 'pending',
          sentByMe: true,
        );
      }
      if (_demoIncomingFriendRequestIds.contains(userId)) {
        return FriendshipItem(
          id: userId,
          profile: resolvedProfile,
          status: 'pending',
          sentByMe: false,
        );
      }
      return null;
    }
    final me = currentUserId!;
    final row = await _client!
        .from('friendships')
        .select()
        .or(
          'and(requester_id.eq.$me,addressee_id.eq.$userId),and(requester_id.eq.$userId,addressee_id.eq.$me)',
        )
        .inFilter('status', const ['pending', 'accepted'])
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    final resolvedProfile = profile ?? await getProfile(userId);
    if (resolvedProfile == null) return null;
    return FriendshipItem(
      id: row['id'] as String,
      profile: resolvedProfile,
      status: row['status'] as String,
      sentByMe: row['requester_id'] == me,
    );
  }

  Future<String> startConversation(String userId) async {
    if (!isLive) return 'demo-$userId';
    return await _client!.rpc(
          'start_direct_conversation',
          params: {'other_user': userId},
        )
        as String;
  }

  Future<PlatinumContact?> platinumContact(String conversationId) async {
    if (!isLive) return null;
    return _contactRpc('my_platinum_contact', {
      'target_conversation': conversationId,
    });
  }

  Future<PlatinumContact?> claimPlatinumPopup() async {
    if (!isLive) return null;
    return _contactRpc('claim_my_platinum_contact_popup', const {});
  }

  Future<PlatinumContact?> _contactRpc(
    String function,
    Map<String, dynamic> params,
  ) async {
    try {
      final rows = await _client!.rpc(function, params: params) as List;
      return rows.isEmpty
          ? null
          : PlatinumContact.fromJson(
              Map<String, dynamic>.from(rows.first as Map),
            );
    } on PostgrestException catch (error) {
      // Compatibility during additive migration rollout only.
      if (error.code == 'PGRST202' || error.code == '42883') return null;
      rethrow;
    }
  }

  Future<void> readPlatinumContact(PlatinumContact contact) async {
    if (!isLive || contact.isSender || contact.messageId == null) return;
    await _client!.rpc(
      'read_my_platinum_contact',
      params: {
        'target_contact': contact.id,
        'displayed_message': contact.messageId,
      },
    );
  }

  Future<void> ignorePlatinumContact(String contactId) async {
    if (!isLive) return;
    await _client!.rpc(
      'ignore_my_platinum_contact',
      params: {'target_contact': contactId},
    );
  }

  Future<UserProfile?> conversationPartner(String userId) =>
      _conversationPartner(userId);

  Future<List<ConversationItem>> conversations() async {
    if (!isLive) {
      return mockProfiles
          .take(4)
          .map(
            (p) => ConversationItem(
              id: 'demo-${p.id}',
              profile: p,
              preview: 'Start a conversation',
              updatedAt: DateTime.now(),
              blockedByMe: _demoBlockedIds.contains(p.id),
            ),
          )
          .toList();
    }
    final memberships = await _client!
        .from('conversation_members')
        .select('conversation_id')
        .eq('user_id', currentUserId!)
        .isFilter('left_at', null);
    final blockedRows = await _client!
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', currentUserId!);
    final blockedIds = blockedRows
        .map((row) => row['blocked_id'] as String)
        .toSet();
    final hiddenMessageRows = await _client!
        .from('message_deletions')
        .select('message_id')
        .eq('user_id', currentUserId!);
    final hiddenMessageIds = hiddenMessageRows
        .map((row) => row['message_id'] as String)
        .toSet();
    final result = <ConversationItem>[];
    for (final membership in memberships) {
      final conversationId = membership['conversation_id'] as String;
      final others = await _client!
          .from('conversation_members')
          .select('user_id')
          .eq('conversation_id', conversationId)
          .neq('user_id', currentUserId!)
          .isFilter('left_at', null)
          .limit(1);
      if (others.isEmpty) continue;
      final profile = await _conversationPartner(
        others.first['user_id'] as String,
      );
      if (profile == null) continue;
      final clearRow = await _client!
          .from('conversation_clears')
          .select('cleared_at')
          .eq('conversation_id', conversationId)
          .eq('user_id', currentUserId!)
          .maybeSingle();
      final clearedAt = DateTime.tryParse(
        clearRow?['cleared_at'] as String? ?? '',
      );
      final latest = await _client!
          .from('messages')
          .select('id, body, kind, created_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: false)
          .limit(50);
      latest.removeWhere((message) => hiddenMessageIds.contains(message['id']));
      if (latest.length > 1) latest.removeRange(1, latest.length);
      if (latest.isNotEmpty &&
          clearedAt != null &&
          !DateTime.parse(
            latest.first['created_at'] as String,
          ).isAfter(clearedAt)) {
        latest.clear();
      }
      final readRow = await _client!
          .from('conversation_reads')
          .select('last_read_at')
          .eq('conversation_id', conversationId)
          .eq('user_id', currentUserId!)
          .maybeSingle();
      final unreadRows = await _client!
          .from('messages')
          .select('id')
          .eq('conversation_id', conversationId)
          .neq('sender_id', currentUserId!)
          .gt(
            'created_at',
            _latestTimestamp(
              readRow?['last_read_at'] as String?,
              clearRow?['cleared_at'] as String?,
            ),
          );
      unreadRows.removeWhere(
        (message) => hiddenMessageIds.contains(message['id']),
      );
      result.add(
        ConversationItem(
          id: conversationId,
          profile: profile,
          preview: latest.isEmpty
              ? 'Start a conversation'
              : (latest.first['body'] as String? ?? 'Media'),
          updatedAt: latest.isEmpty
              ? DateTime.now()
              : DateTime.parse(latest.first['created_at'] as String),
          unread: unreadRows.length,
          blockedByMe: blockedIds.contains(profile.id),
        ),
      );
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  Future<int> unreadMessageCount() async {
    if (!isLive) {
      final items = await conversations();
      return items.fold<int>(0, (total, item) => total + item.unread);
    }
    final result = await _client!.rpc('my_unread_message_count');
    return (result as num?)?.toInt() ?? 0;
  }

  Stream<int> watchUnreadMessageCount() {
    if (!isLive) {
      return Stream<int>.multi((controller) {
        Future<void> emit() async => controller.add(await unreadMessageCount());
        unawaited(emit());
        final messages = _demoMessageStream.stream.listen((_) => emit());
        final refreshes = _messageCountRefresh.stream.listen((_) => emit());
        controller.onCancel = () {
          unawaited(messages.cancel());
          unawaited(refreshes.cancel());
        };
      });
    }
    return Stream<int>.multi((controller) {
      var active = true;
      Future<void> emit() async {
        try {
          final count = await unreadMessageCount();
          if (active) controller.add(count);
        } catch (error, stackTrace) {
          if (active) controller.addError(error, stackTrace);
        }
      }

      unawaited(emit());
      final messages = _client!
          .from('messages')
          .stream(primaryKey: ['id'])
          .listen((_) => unawaited(emit()));
      final reads = _client!
          .from('conversation_reads')
          .stream(primaryKey: ['conversation_id', 'user_id'])
          .eq('user_id', currentUserId!)
          .listen((_) => unawaited(emit()));
      final refreshes = _messageCountRefresh.stream.listen(
        (_) => unawaited(emit()),
      );
      final timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(emit()),
      );
      controller.onCancel = () {
        active = false;
        timer.cancel();
        unawaited(messages.cancel());
        unawaited(reads.cancel());
        unawaited(refreshes.cancel());
      };
    });
  }

  Stream<List<MapLovMessage>> watchMessages(String conversationId) {
    if (!isLive) {
      return Stream<List<MapLovMessage>>.multi((controller) {
        List<MapLovMessage> visible(List<MapLovMessage> messages) {
          final clearedAt = _demoConversationClearedAt[conversationId];
          return List.unmodifiable(
            messages
                .where(
                  (message) =>
                      !_demoHiddenMessageIds.contains(message.id) &&
                      (clearedAt == null ||
                          message.createdAt.isAfter(clearedAt)),
                )
                .toList(),
          );
        }

        controller.add(visible(_demoMessages));
        final subscription = _demoMessageStream.stream.listen(
          (messages) => controller.add(visible(messages)),
        );
        controller.onCancel = subscription.cancel;
      });
    }
    return Stream<List<MapLovMessage>>.multi((controller) {
      var latestRows = <Map<String, dynamic>>[];
      var revision = 0;
      var active = true;
      Future<void> emit() async {
        final rows = latestRows;
        final thisRevision = ++revision;
        try {
          final clearRow = await _client!
              .from('conversation_clears')
              .select('cleared_at')
              .eq('conversation_id', conversationId)
              .eq('user_id', currentUserId!)
              .maybeSingle();
          final clearedAt = DateTime.tryParse(
            clearRow?['cleared_at'] as String? ?? '',
          );
          final otherReads = await _client!
              .from('conversation_reads')
              .select('last_read_at')
              .eq('conversation_id', conversationId)
              .neq('user_id', currentUserId!)
              .order('last_read_at', ascending: false)
              .limit(1);
          final readAt = otherReads.isEmpty
              ? null
              : DateTime.tryParse(otherReads.first['last_read_at'] as String);
          final hiddenRows = await _client!
              .from('message_deletions')
              .select('message_id')
              .eq('user_id', currentUserId!);
          final hiddenIds = hiddenRows
              .map((row) => row['message_id'] as String)
              .toSet();
          final rowsById = {for (final row in rows) row['id'] as String: row};
          final reactionRows = rows.isEmpty
              ? <Map<String, dynamic>>[]
              : await _client!
                    .from('message_reactions')
                    .select('message_id,user_id,emoji')
                    .inFilter('message_id', rowsById.keys.toList());
          final reactionsById = <String, List<Map<String, String>>>{};
          for (final reaction in reactionRows) {
            reactionsById
                .putIfAbsent(reaction['message_id'] as String, () => [])
                .add({
                  'user_id': reaction['user_id'] as String,
                  'emoji': reaction['emoji'] as String,
                });
          }
          final visible = await Future.wait(
            rows
                .where(
                  (row) =>
                      !hiddenIds.contains(row['id']) &&
                      (clearedAt == null ||
                          DateTime.parse(
                            row['created_at'] as String,
                          ).isAfter(clearedAt)),
                )
                .map(
                  (row) => _messageFromRow(
                    row,
                    otherReadAt: readAt,
                    replyRow: rowsById[row['reply_to_id']],
                    reactions: reactionsById[row['id']] ?? const [],
                  ),
                ),
          );
          if (active && thisRevision == revision) controller.add(visible);
        } catch (error, stackTrace) {
          if (active) controller.addError(error, stackTrace);
        }
      }

      final messageSubscription = _client!
          .from('messages')
          .stream(primaryKey: ['id'])
          .eq('conversation_id', conversationId)
          .order('created_at')
          .listen((rows) {
            latestRows = rows;
            unawaited(emit());
          }, onError: controller.addError);
      final reactionSubscription = _client!
          .from('message_reactions')
          .stream(primaryKey: ['message_id', 'user_id'])
          .eq('conversation_id', conversationId)
          .listen((_) => unawaited(emit()), onError: controller.addError);
      controller.onCancel = () {
        active = false;
        unawaited(messageSubscription.cancel());
        unawaited(reactionSubscription.cancel());
      };
    });
  }

  String _latestTimestamp(String? first, String? second) {
    final firstDate = DateTime.tryParse(first ?? '');
    final secondDate = DateTime.tryParse(second ?? '');
    if (firstDate == null) return second ?? '1970-01-01T00:00:00Z';
    if (secondDate == null) return first!;
    return firstDate.isAfter(secondDate) ? first! : second!;
  }

  String createClientMessageId() => _uuid.v4();

  Future<void> sendMessage(
    String conversationId,
    String body, {
    String? clientMessageId,
    String? replyToId,
  }) async {
    final text = body.trim();
    if (text.isEmpty) return;
    final requestId = clientMessageId ?? createClientMessageId();
    if (!isLive) {
      if (_demoMessages.any((message) => message.id == requestId)) return;
      _demoMessages.add(
        MapLovMessage(
          id: requestId,
          senderId: 'me',
          kind: 'text',
          body: text,
          replyToId: replyToId,
          createdAt: DateTime.now(),
        ),
      );
      _demoMessageStream.add(List.unmodifiable(_demoMessages));
      return;
    }
    try {
      await _client!.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': currentUserId!,
        'kind': 'text',
        'body': text,
        'client_message_id': requestId,
        'reply_to_id': ?replyToId,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  Future<void> sendMessageMedia({
    required String conversationId,
    required Uint8List bytes,
    required String extension,
    required String kind,
    String? fileName,
    String? clientMessageId,
  }) async {
    final requestId = clientMessageId ?? createClientMessageId();
    _validateMedia(
      bytes,
      extension,
      allowed: switch (kind) {
        'voice' => const {'m4a', 'aac', 'mp3', 'ogg'},
        'document' => const {
          'pdf',
          'doc',
          'docx',
          'txt',
          'rtf',
          'csv',
          'xls',
          'xlsx',
          'ppt',
          'pptx',
          'zip',
        },
        _ => const {'jpg', 'jpeg', 'png', 'webp'},
      },
      maxBytes: 25 * 1024 * 1024,
    );
    if (!isLive) {
      if (_demoMessages.any((message) => message.id == requestId)) return;
      _demoMessages.add(
        MapLovMessage(
          id: requestId,
          senderId: 'me',
          kind: kind,
          body:
              fileName ?? (kind == 'voice' ? 'Voice message' : 'Photo message'),
          mediaBytes: bytes,
          createdAt: DateTime.now(),
        ),
      );
      _demoMessageStream.add(List.unmodifiable(_demoMessages));
      return;
    }
    final path = '${currentUserId!}/$conversationId/$requestId.$extension';
    await _client!.storage
        .from('chat-media')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: switch (extension.toLowerCase()) {
              'jpg' || 'jpeg' => 'image/jpeg',
              'png' => 'image/png',
              'webp' => 'image/webp',
              'm4a' => 'audio/mp4',
              'aac' => 'audio/aac',
              'mp3' => 'audio/mpeg',
              'ogg' => 'audio/ogg',
              'pdf' => 'application/pdf',
              'doc' => 'application/msword',
              'docx' =>
                'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
              'txt' => 'text/plain',
              'rtf' => 'application/rtf',
              'csv' => 'text/csv',
              'xls' => 'application/vnd.ms-excel',
              'xlsx' =>
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              'ppt' => 'application/vnd.ms-powerpoint',
              'pptx' =>
                'application/vnd.openxmlformats-officedocument.presentationml.presentation',
              'zip' => 'application/zip',
              _ => 'application/octet-stream',
            },
          ),
        );
    try {
      await _client!.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': currentUserId!,
        'kind': kind,
        'body': fileName,
        'media_path': path,
        'client_message_id': requestId,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  Future<void> setMessageReaction(String messageId, String? emoji) async {
    if (!isLive) return;
    if (emoji == null) {
      await _client!
          .from('message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', currentUserId!);
      return;
    }
    await _client!.from('message_reactions').upsert({
      'message_id': messageId,
      'user_id': currentUserId!,
      'emoji': emoji,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'message_id,user_id');
  }

  Future<void> markConversationRead(String conversationId) async {
    if (!isLive) {
      _demoReadConversations.add(conversationId);
      _messageCountRefresh.add(null);
      return;
    }
    final readAt = DateTime.now().toUtc().toIso8601String();
    await Future.wait([
      _client!.from('conversation_reads').upsert({
        'conversation_id': conversationId,
        'user_id': currentUserId!,
        'last_read_at': readAt,
      }),
      _client!
          .from('notifications')
          .update({'read_at': readAt})
          .eq('user_id', currentUserId!)
          .eq('kind', 'message')
          .eq('entity_type', 'conversation')
          .eq('entity_id', conversationId)
          .isFilter('read_at', null),
    ]);
    _messageCountRefresh.add(null);
  }

  Future<void> deleteMessage(
    String messageId, {
    required bool forEveryone,
  }) async {
    if (!isLive) {
      final index = _demoMessages.indexWhere(
        (message) => message.id == messageId,
      );
      if (index >= 0) {
        if (forEveryone) {
          final old = _demoMessages[index];
          _demoMessages[index] = MapLovMessage(
            id: old.id,
            senderId: old.senderId,
            kind: old.kind,
            createdAt: old.createdAt,
            deleted: true,
          );
        } else {
          _demoHiddenMessageIds.add(messageId);
        }
        _demoMessageStream.add(List.unmodifiable(_demoMessages));
      }
      return;
    }
    await _client!.rpc(
      'delete_my_message_with_scope',
      params: {'target_message': messageId, 'delete_for_everyone': forEveryone},
    );
  }

  Future<DateTime> clearConversation(
    String conversationId, {
    required bool forEveryone,
  }) async {
    final clearedAt = DateTime.now().toUtc();
    if (!isLive) {
      _demoConversationClearedAt[conversationId] = clearedAt;
      _demoMessageStream.add(List.unmodifiable(_demoMessages));
      return clearedAt;
    }
    final value = await _client!.rpc(
      'clear_my_conversation_with_scope',
      params: {
        'target_conversation': conversationId,
        'clear_for_everyone': forEveryone,
      },
    );
    return DateTime.tryParse(value as String? ?? '') ?? clearedAt;
  }

  Future<List<MapLovPost>> posts() async {
    if (!isLive) {
      if (_demoPosts.isNotEmpty) return List.unmodifiable(_demoPosts);
      return mockProfiles
          .take(3)
          .map(
            (profile) => MapLovPost(
              id: 'demo-post-${profile.id}',
              author: profile,
              body: 'A perfect day exploring the city ✨',
              mediaUrl: profile.imagePath,
              createdAt: DateTime.now(),
            ),
          )
          .toList();
    }
    final rows = await _client!
        .from('posts')
        .select()
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false)
        .limit(100);
    final result = <MapLovPost>[];
    for (final row in rows) {
      final author = await getProfile(row['author_id'] as String);
      if (author == null) continue;
      final media = await _client!
          .from('post_media')
          .select('storage_path')
          .eq('post_id', row['id'])
          .order('display_order');
      final mediaUrls = await Future.wait(
        media.map(
          (item) => _signedUrl('post-media', item['storage_path'] as String),
        ),
      );
      final likes = await _client!
          .from('post_likes')
          .select('user_id')
          .eq('post_id', row['id']);
      final comments = await _client!
          .from('post_comments')
          .select('id')
          .eq('post_id', row['id'])
          .isFilter('deleted_at', null);
      result.add(
        MapLovPost(
          id: row['id'] as String,
          author: author,
          body: row['body'] as String? ?? '',
          mediaUrl: mediaUrls.firstOrNull,
          mediaUrls: mediaUrls,
          createdAt: DateTime.parse(row['created_at'] as String),
          likes: likes.length,
          comments: comments.length,
          likedByMe: likes.any((like) => like['user_id'] == currentUserId),
          commentsEnabled: row['comments_enabled'] as bool? ?? true,
          mine: row['author_id'] == currentUserId,
        ),
      );
    }
    return result;
  }

  Future<void> createPost({
    required String body,
    required bool commentsEnabled,
    Uint8List? image,
    String extension = 'jpg',
    List<Uint8List> images = const [],
    List<String> extensions = const [],
  }) async {
    if (!isLive) {
      _demoPosts.insert(
        0,
        MapLovPost(
          id: _uuid.v4(),
          author: mockProfiles.first,
          body: body,
          createdAt: DateTime.now(),
          commentsEnabled: commentsEnabled,
        ),
      );
      return;
    }
    final postId = await _client!.rpc(
      'create_my_post',
      params: {
        'post_body': body.trim().isEmpty ? null : body.trim(),
        'allow_comments': commentsEnabled,
      },
    );
    if (postId is! String || postId.isEmpty) {
      throw StateError('The post could not be created.');
    }
    final selectedImages = images.isNotEmpty
        ? images
        : image == null
        ? const <Uint8List>[]
        : [image];
    final selectedExtensions = extensions.isNotEmpty ? extensions : [extension];
    if (selectedImages.isNotEmpty) {
      for (var index = 0; index < selectedImages.length; index++) {
        final ext = index < selectedExtensions.length
            ? selectedExtensions[index]
            : 'jpg';
        _validateMedia(
          selectedImages[index],
          ext,
          allowed: const {'jpg', 'jpeg', 'png', 'webp'},
          maxBytes: 15 * 1024 * 1024,
        );
        final path = '${currentUserId!}/$postId/${_uuid.v4()}.$ext';
        await _client!.storage
            .from('post-media')
            .uploadBinary(path, selectedImages[index]);
        await _client!.from('post_media').insert({
          'post_id': postId,
          'storage_path': path,
          'display_order': index,
        });
      }
    }
  }

  Future<void> togglePostLike(MapLovPost post) async {
    if (!isLive) return;
    if (post.likedByMe) {
      await _client!
          .from('post_likes')
          .delete()
          .eq('post_id', post.id)
          .eq('user_id', currentUserId!);
    } else {
      await _client!.from('post_likes').insert({
        'post_id': post.id,
        'user_id': currentUserId!,
      });
    }
  }

  Future<void> addPostComment(String postId, String body) async {
    if (!isLive || body.trim().isEmpty) return;
    await _client!.from('post_comments').insert({
      'post_id': postId,
      'author_id': currentUserId!,
      'body': body.trim(),
    });
  }

  Future<List<PostCommentItem>> postComments(String postId) async {
    if (!isLive) {
      return [
        PostCommentItem(
          id: 'demo-comment',
          author: mockProfiles.first,
          body: 'This looks wonderful!',
          mine: false,
        ),
      ];
    }
    final rows = await _client!
        .from('post_comments')
        .select()
        .eq('post_id', postId)
        .isFilter('deleted_at', null)
        .order('created_at');
    final result = <PostCommentItem>[];
    for (final row in rows) {
      final author = await getProfile(row['author_id'] as String);
      if (author != null) {
        result.add(
          PostCommentItem(
            id: row['id'] as String,
            author: author,
            body: row['body'] as String,
            mine: row['author_id'] == currentUserId,
          ),
        );
      }
    }
    return result;
  }

  Future<void> updatePostComment(String id, String body) async {
    if (!isLive || body.trim().isEmpty) return;
    await _client!
        .from('post_comments')
        .update({'body': body.trim()})
        .eq('id', id)
        .eq('author_id', currentUserId!);
  }

  Future<void> deletePostComment(String id) async {
    if (!isLive) return;
    await _client!
        .from('post_comments')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('author_id', currentUserId!);
  }

  Future<void> deletePost(String id) async {
    if (!isLive) {
      _demoPosts.removeWhere((post) => post.id == id);
      return;
    }
    await _client!
        .from('posts')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('author_id', currentUserId!);
  }

  Future<List<GardenAlbumItem>> gardenAlbums({String? ownerId}) async {
    if (!isLive) {
      return [
        GardenAlbumItem(
          id: 'demo-garden',
          ownerId: ownerId ?? 'me',
          title: 'My private moments',
          photoCount: 6,
        ),
      ];
    }
    final List<dynamic> rows;
    if (ownerId != null && ownerId != currentUserId) {
      rows = List<dynamic>.from(
        await _client!.rpc(
          'garden_album_summaries',
          params: {'album_owner': ownerId},
        ),
      );
    } else {
      rows = await _client!
          .from('garden_albums')
          .select()
          .eq('owner_id', currentUserId!)
          .order('created_at');
    }
    final result = <GardenAlbumItem>[];
    final requestRows = ownerId != null && ownerId != currentUserId
        ? await _client!
              .from('garden_access_requests')
              .select('album_id, status, expires_at')
              .eq('requester_id', currentUserId!)
              .order('requested_at', ascending: false)
        : const <dynamic>[];
    for (final row in rows) {
      final count = row['photo_count'] as int?;
      final photos = count == null
          ? await _client!
                .from('garden_photos')
                .select('id')
                .eq('album_id', row['id'])
          : const <dynamic>[];
      result.add(
        GardenAlbumItem(
          id: row['id'] as String,
          ownerId: row['owner_id'] as String,
          title: row['title'] as String,
          description: row['description'] as String? ?? '',
          coverUrl: row['cover_path'] == null
              ? null
              : await _signedUrl('secret-garden', row['cover_path'] as String),
          photoCount: count ?? photos.length,
          accessStatus:
              requestRows
                      .where((request) => request['album_id'] == row['id'])
                      .firstOrNull?['status']
                  as String?,
          expiresAt: DateTime.tryParse(
            requestRows
                        .where((request) => request['album_id'] == row['id'])
                        .firstOrNull?['expires_at']
                    as String? ??
                '',
          ),
        ),
      );
    }
    return result;
  }

  Future<String> createGardenAlbum(String title) async {
    if (!isLive) return 'demo-garden';
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Album name is required.');
    }
    final requestStartedAt = DateTime.now().toUtc().subtract(
      const Duration(seconds: 5),
    );
    try {
      final result = await _client!.rpc(
        'create_my_garden_album',
        params: {'album_title': normalizedTitle},
      );
      if (result is String && result.isNotEmpty) return result;

      final created = await _confirmRecentGardenAlbum(
        title: normalizedTitle,
        createdAfter: requestStartedAt,
      );
      if (created != null) return created;
      throw StateError('The private album was created without an identifier.');
    } on PostgrestException catch (error) {
      final created = await _confirmRecentGardenAlbum(
        title: normalizedTitle,
        createdAfter: requestStartedAt,
      );
      if (created != null) return created;
      if (error.code != 'PGRST202' && error.code != '42883') rethrow;
      final row = await _client!
          .from('garden_albums')
          .insert({'owner_id': currentUserId!, 'title': normalizedTitle})
          .select('id')
          .single();
      return row['id'] as String;
    } catch (_) {
      final created = await _confirmRecentGardenAlbum(
        title: normalizedTitle,
        createdAfter: requestStartedAt,
      );
      if (created != null) return created;
      rethrow;
    }
  }

  Future<String?> _confirmRecentGardenAlbum({
    required String title,
    required DateTime createdAfter,
  }) async {
    try {
      final rows = await _client!
          .from('garden_albums')
          .select('id')
          .eq('owner_id', currentUserId!)
          .eq('title', title)
          .gte('created_at', createdAfter.toIso8601String())
          .order('created_at', ascending: false)
          .limit(1);
      return rows.isEmpty ? null : rows.first['id'] as String;
    } catch (_) {
      return null;
    }
  }

  Future<void> uploadGardenPhoto({
    required String albumId,
    required Uint8List bytes,
    required String extension,
  }) async {
    _validateMedia(
      bytes,
      extension,
      allowed: const {'jpg', 'jpeg', 'png', 'webp'},
      maxBytes: 10 * 1024 * 1024,
    );
    if (!isLive) return;
    final existing = await _client!
        .from('garden_photos')
        .select('id')
        .eq('album_id', albumId);
    final path = '${currentUserId!}/$albumId/${_uuid.v4()}.$extension';
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw ArgumentError.value(extension, 'extension'),
    };
    await _client!.storage
        .from('secret-garden')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    try {
      await _client!.from('garden_photos').insert({
        'album_id': albumId,
        'owner_id': currentUserId!,
        'storage_path': path,
        'display_order': existing.length,
      });
    } catch (_) {
      await _client!.storage.from('secret-garden').remove([path]);
      rethrow;
    }
  }

  Future<List<String>> gardenPhotoUrls(String albumId) async {
    if (!isLive) {
      return mockProfiles.map((profile) => profile.imagePath).toList();
    }
    final rows = await _client!
        .from('garden_photos')
        .select('storage_path')
        .eq('album_id', albumId)
        .order('display_order');
    return Future.wait(
      rows.map(
        (row) => _signedUrl('secret-garden', row['storage_path'] as String),
      ),
    );
  }

  Future<void> requestGardenAccess(String albumId, int? seconds) async {
    if (!isLive) return;
    if (!(await subscriptionInfo()).isPremium) {
      throw StateError('Secret album access requires Premium Plus.');
    }
    await _client!.from('garden_access_requests').insert({
      'album_id': albumId,
      'requester_id': currentUserId!,
      'requested_duration_seconds': seconds,
    });
  }

  Future<List<GardenRequestItem>> gardenRequests() async {
    if (!isLive) {
      return mockProfiles
          .take(2)
          .map(
            (profile) => GardenRequestItem(
              id: profile.id,
              albumId: 'demo-garden',
              requester: profile,
              status: 'pending',
              requestedSeconds: 600,
            ),
          )
          .toList();
    }
    final albums = await gardenAlbums();
    if (albums.isEmpty) return [];
    final rows = await _client!
        .from('garden_access_requests')
        .select()
        .inFilter('album_id', albums.map((a) => a.id).toList())
        .eq('status', 'pending');
    final result = <GardenRequestItem>[];
    for (final row in rows) {
      final requester = await getProfile(row['requester_id'] as String);
      if (requester != null) {
        result.add(
          GardenRequestItem(
            id: row['id'] as String,
            albumId: row['album_id'] as String,
            requester: requester,
            status: row['status'] as String,
            requestedSeconds: row['requested_duration_seconds'] as int?,
          ),
        );
      }
    }
    return result;
  }

  Future<void> respondGardenRequest(
    String id, {
    required bool allow,
    int? seconds,
  }) async {
    if (!isLive) return;
    final now = DateTime.now().toUtc();
    await _client!
        .from('garden_access_requests')
        .update({
          'status': allow ? 'approved' : 'declined',
          'responded_at': now.toIso8601String(),
          'granted_duration_seconds': allow ? seconds : null,
          'expires_at': allow && seconds != null
              ? now.add(Duration(seconds: seconds)).toIso8601String()
              : null,
        })
        .eq('id', id);
  }

  Future<List<Map<String, dynamic>>> gardenAccessHistory() async {
    if (!isLive) return [];
    final albums = await gardenAlbums();
    if (albums.isEmpty) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('garden_access_requests')
          .select()
          .inFilter('album_id', albums.map((album) => album.id).toList())
          .order('requested_at', ascending: false),
    );
  }

  Future<List<Map<String, dynamic>>> myGardenRequests() async {
    if (!isLive) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('garden_access_requests')
          .select()
          .eq('requester_id', currentUserId!)
          .order('requested_at', ascending: false),
    );
  }

  Future<void> revokeGardenAccess(String requestId) async {
    if (!isLive) return;
    await _client!
        .from('garden_access_requests')
        .update({
          'status': 'revoked',
          'revoked_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', requestId);
  }

  Future<void> renameGardenAlbum(String id, String title) async {
    if (!isLive || title.trim().isEmpty) return;
    await _client!
        .from('garden_albums')
        .update({'title': title.trim()})
        .eq('id', id)
        .eq('owner_id', currentUserId!);
  }

  Future<void> deleteGardenAlbum(String id) async {
    if (!isLive) return;
    final photos = await _client!
        .from('garden_photos')
        .select('storage_path')
        .eq('album_id', id);
    if (photos.isNotEmpty) {
      await _client!.storage
          .from('secret-garden')
          .remove(
            photos.map((photo) => photo['storage_path'] as String).toList(),
          );
    }
    await _client!
        .from('garden_albums')
        .delete()
        .eq('id', id)
        .eq('owner_id', currentUserId!);
  }

  Future<void> deleteGardenPhoto(String id, String path) async {
    if (!isLive) return;
    await _client!.from('garden_photos').delete().eq('id', id);
    await _client!.storage.from('secret-garden').remove([path]);
  }

  Future<List<Map<String, dynamic>>> gardenPhotos(String albumId) async {
    if (!isLive) return [];
    final rows = await _client!
        .from('garden_photos')
        .select()
        .eq('album_id', albumId)
        .order('display_order');
    return Future.wait(
      rows.map((row) async {
        final value = Map<String, dynamic>.from(row);
        value['url'] = await _signedUrl(
          'secret-garden',
          row['storage_path'] as String,
        );
        return value;
      }),
    );
  }

  Future<void> blockUser(String userId) async {
    if (!isLive) {
      _demoBlockedIds.add(userId);
      return;
    }
    await _client!.from('blocks').insert({
      'blocker_id': currentUserId!,
      'blocked_id': userId,
    });
    clearDiscoveryCache();
  }

  Future<String> chatBlockState(String userId) async {
    if (!isLive) return _demoBlockedIds.contains(userId) ? 'outgoing' : 'none';
    final value = await _client!.rpc(
      'chat_block_state',
      params: {'other_user': userId},
    );
    return value is String ? value : 'none';
  }

  Future<void> unblockUser(String userId) async {
    if (!isLive) {
      _demoBlockedIds.remove(userId);
      return;
    }
    await _client!
        .from('blocks')
        .delete()
        .eq('blocker_id', currentUserId!)
        .eq('blocked_id', userId);
    clearDiscoveryCache();
  }

  Future<List<UserProfile>> blockedUsers() async {
    if (!isLive) {
      return mockProfiles.where((p) => _demoBlockedIds.contains(p.id)).toList();
    }
    final rows = await _client!
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', currentUserId!);
    final result = <UserProfile>[];
    for (final row in rows) {
      final profile = await _conversationPartner(row['blocked_id'] as String);
      if (profile != null) result.add(profile);
    }
    return result;
  }

  Future<void> report({
    required String targetType,
    required String targetId,
    required String reason,
    String? comment,
    String? conversationId,
  }) async {
    if (!isLive) return;
    if (targetType == 'user' || targetType == 'message') {
      try {
        final response = await _client!.functions.invoke(
          'report-conversation-evidence',
          body: {
            'targetType': targetType,
            'targetId': targetId,
            'reason': reason,
            'comment': comment,
            'conversationId': conversationId,
          },
        );
        if (response.status != 200 ||
            response.data is! Map ||
            response.data['saved'] != true) {
          throw const ReportSubmissionException('evidence_unavailable');
        }
      } on FunctionException catch (error) {
        final details = error.details;
        Map<String, dynamic> body = const {};
        if (details is Map) {
          body = Map<String, dynamic>.from(details);
        } else if (details is String && details.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(details);
            if (decoded is Map) body = Map<String, dynamic>.from(decoded);
          } on FormatException {
            // The gateway can return plain text; use a stable fallback.
          }
        }
        throw ReportSubmissionException(
          body['error'] is String
              ? body['error'] as String
              : 'report_unavailable',
        );
      }
      return;
    }
    try {
      await _client!
          .from('reports')
          .insert({
            'reporter_id': currentUserId!,
            'target_type': targetType,
            'target_id': targetId,
            'reason': reason,
            'comment': comment,
            'reported_conversation_id': ?conversationId,
          })
          .select('id')
          .single();
    } on PostgrestException catch (error) {
      if (!error.message.contains('already under review')) rethrow;
      final existing = await _client!
          .from('reports')
          .select('id')
          .eq('reporter_id', currentUserId!)
          .eq('target_type', targetType)
          .eq('target_id', targetId)
          .inFilter('status', ['open', 'under_review'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (existing == null) rethrow;
    }
  }

  /// Returns false when this account has already reported the same photo.
  Future<bool> reportPhoto(String photoId) async {
    if (!isLive) return _demoReportedPhotoIds.add(photoId);
    try {
      await report(
        targetType: 'photo',
        targetId: photoId,
        reason: 'Inappropriate photo',
        comment: 'Reported from the full-screen photo viewer.',
      );
      return true;
    } on PostgrestException catch (error) {
      if (error.code == '23505') return false;
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> moderatedProfileQueue() async {
    if (!isLive) return [];
    final cases = List<Map<String, dynamic>>.from(
      await _client!
          .from('profile_moderation_cases')
          .select()
          .eq('status', 'under_review')
          .order('opened_at'),
    );
    final result = <Map<String, dynamic>>[];
    for (final moderationCase in cases) {
      final profile = await _client!
          .from('profiles')
          .select('id, first_name, city, country_name, status, is_discoverable')
          .eq('id', moderationCase['profile_id'])
          .maybeSingle();
      if (profile == null) continue;
      final reports = List<Map<String, dynamic>>.from(
        await _client!
            .from('reports')
            .select('id, reporter_id, reason, comment, status, created_at')
            .eq('target_type', 'user')
            .eq('target_id', moderationCase['profile_id'])
            .order('created_at'),
      );
      result.add({...moderationCase, 'profile': profile, 'reports': reports});
    }
    return result;
  }

  Future<void> decideModeratedProfile(
    String profileId,
    String decision, {
    String? notes,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'decide_profile_moderation',
      params: {
        'profile_id_value': profileId,
        'decision_value': decision,
        'notes_value': notes,
      },
    );
  }

  Future<List<Map<String, dynamic>>> moderatedPhotoQueue() async {
    if (!isLive) return [];
    final cases = List<Map<String, dynamic>>.from(
      await _client!
          .from('photo_moderation_cases')
          .select()
          .eq('status', 'under_review')
          .order('opened_at'),
    );
    final result = <Map<String, dynamic>>[];
    for (final moderationCase in cases) {
      final photo = await _client!
          .from('profile_photos')
          .select('id, user_id, storage_path, moderation_status, hidden_at')
          .eq('id', moderationCase['photo_id'])
          .maybeSingle();
      if (photo == null) continue;
      final reports = List<Map<String, dynamic>>.from(
        await _client!
            .from('reports')
            .select('id, reporter_id, reason, comment, status, created_at')
            .eq('target_type', 'photo')
            .eq('target_id', moderationCase['photo_id'])
            .order('created_at'),
      );
      result.add({
        ...moderationCase,
        'photo': photo,
        'url': await _signedUrl(
          'profile-media',
          photo['storage_path'] as String,
        ),
        'reports': reports,
      });
    }
    return result;
  }

  Future<void> approveModeratedPhoto(String photoId, {String? notes}) async {
    if (!isLive) return;
    await _client!
        .from('profile_photos')
        .update({
          'moderation_status': 'visible',
          'hidden_at': null,
          'moderation_notes': notes,
        })
        .eq('id', photoId);
    await _client!
        .from('photo_moderation_cases')
        .update({
          'status': 'approved',
          'decided_at': DateTime.now().toUtc().toIso8601String(),
          'decided_by': currentUserId!,
          'decision_notes': notes,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('photo_id', photoId);
    await _client!
        .from('reports')
        .update({
          'status': 'dismissed',
          'resolved_at': DateTime.now().toUtc().toIso8601String(),
          'resolution_notes': notes ?? 'Photo approved by moderation.',
        })
        .eq('target_type', 'photo')
        .eq('target_id', photoId)
        .inFilter('status', ['open', 'under_review']);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'photo_approved',
      'target_type': 'photo',
      'target_id': photoId,
    });
  }

  Future<void> deleteModeratedPhoto(String photoId) async {
    if (!isLive) return;
    final photo = await _client!
        .from('profile_photos')
        .select('storage_path')
        .eq('id', photoId)
        .maybeSingle();
    if (photo == null) return;
    await _client!
        .from('reports')
        .update({
          'status': 'resolved',
          'resolved_at': DateTime.now().toUtc().toIso8601String(),
          'resolution_notes': 'Photo permanently removed by moderation.',
        })
        .eq('target_type', 'photo')
        .eq('target_id', photoId)
        .inFilter('status', ['open', 'under_review']);
    await _client!.from('profile_photos').delete().eq('id', photoId);
    await _client!.storage.from('profile-media').remove([
      photo['storage_path'] as String,
    ]);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'photo_removed',
      'target_type': 'photo',
      'target_id': photoId,
    });
  }

  Future<List<Map<String, dynamic>>> moderationReports({
    bool pendingOnly = false,
  }) async {
    if (!isLive) return [];
    final rows = List<Map<String, dynamic>>.from(
      pendingOnly
          ? await _client!
                .from('reports')
                .select()
                .inFilter('status', ['open', 'under_review'])
                .order('created_at', ascending: false)
          : await _client!
                .from('reports')
                .select()
                .order('created_at', ascending: false),
    );
    if (rows.isEmpty) return rows;

    final safetyActions = await _client!
        .from('child_safety_case_actions')
        .select(
          'report_reference, action, authority, authority_reference, rationale, recorded_at',
        )
        .inFilter(
          'report_reference',
          rows.map((row) => row['id'] as String).toList(),
        )
        .order('recorded_at', ascending: false);
    final latestSafetyAction = <String, Map<String, dynamic>>{};
    for (final action in safetyActions) {
      latestSafetyAction.putIfAbsent(
        action['report_reference'] as String,
        () => Map<String, dynamic>.from(action),
      );
    }
    for (final report in rows) {
      report['child_safety_action'] = latestSafetyAction[report['id']];
    }
    rows.sort((a, b) {
      bool urgent(Map<String, dynamic> row) =>
          row['status'] == 'open' || row['status'] == 'under_review';
      bool safety(Map<String, dynamic> row) =>
          row['reason'] == 'Exploitation sexuelle d’un enfant' ||
          row['reason'] == 'Mineur présumé' ||
          row['reason'] == 'Child sexual exploitation' ||
          row['reason'] == 'Suspected minor';
      final aPriority = urgent(a) && safety(a) ? 0 : 1;
      final bPriority = urgent(b) && safety(b) ? 0 : 1;
      return aPriority.compareTo(bPriority);
    });

    final evidenceRows = await _client!
        .from('report_conversation_evidence')
        .select('report_id, reporter_id, reported_user_id, participant_names')
        .inFilter('report_id', rows.map((row) => row['id'] as String).toList());
    final evidenceByReport = {
      for (final row in evidenceRows) row['report_id'] as String: row,
    };
    final userIds = <String>{};
    for (final report in rows) {
      final evidence = evidenceByReport[report['id']];
      for (final id in [
        evidence?['reporter_id'] ?? report['reporter_id'],
        evidence?['reported_user_id'],
        if (report['target_type'] == 'user') report['target_id'],
      ]) {
        if (id is String) userIds.add(id);
      }
    }
    final liveNames = <String, String>{};
    if (userIds.isNotEmpty) {
      final profiles = await _client!
          .from('profiles')
          .select('id, first_name')
          .inFilter('id', userIds.toList());
      for (final profile in profiles) {
        final name = (profile['first_name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) {
          liveNames[profile['id'] as String] = name;
        }
      }
    }
    for (final report in rows) {
      final evidence = evidenceByReport[report['id']];
      final savedNames = evidence?['participant_names'] as Map? ?? const {};
      String? nameFor(Object? id) {
        if (id is! String) return null;
        final savedName = savedNames[id];
        return savedName is String && savedName.trim().isNotEmpty
            ? savedName.trim()
            : liveNames[id];
      }

      report['reporter_name'] = nameFor(
        evidence?['reporter_id'] ?? report['reporter_id'],
      );
      report['reported_user_name'] = nameFor(
        evidence?['reported_user_id'] ??
            (report['target_type'] == 'user' ? report['target_id'] : null),
      );
    }
    return rows;
  }

  Future<Map<String, dynamic>?> moderationReportEvidence(
    String reportId,
  ) async {
    if (!isLive) return null;
    final row = await _client!
        .from('report_conversation_evidence')
        .select()
        .eq('report_id', reportId)
        .maybeSingle();
    if (row == null) return null;
    final evidence = Map<String, dynamic>.from(row);
    final attachments = List<Map<String, dynamic>>.from(
      (row['attachments'] as List? ?? const []).map(
        (item) => Map<String, dynamic>.from(item as Map),
      ),
    );
    for (final attachment in attachments) {
      attachment['url'] = await _signedUrl(
        'moderation-evidence',
        attachment['path'] as String,
      );
    }
    evidence['attachments'] = attachments;
    return evidence;
  }

  Future<void> moderateReport(String id, String status, {String? notes}) async {
    if (!isLive) return;
    final resolved = status == 'resolved' || status == 'dismissed';
    await _client!
        .from('reports')
        .update({
          'status': status,
          'resolved_at': resolved
              ? DateTime.now().toUtc().toIso8601String()
              : null,
          'resolution_notes': notes?.trim().isEmpty == true ? null : notes,
        })
        .eq('id', id);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'report_$status',
      'target_type': 'report',
      'target_id': id,
    });
  }

  Future<void> recordChildSafetyAction({
    required String reportId,
    required String action,
    String? authority,
    String? reference,
    String? rationale,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'record_child_safety_action',
      params: {
        'report_id_value': reportId,
        'action_value': action,
        'authority_value': authority,
        'reference_value': reference,
        'rationale_value': rationale,
      },
    );
  }

  Future<void> warnReportedUser(String reportId, String notes) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_warn_reported_user',
      params: {'report_id_value': reportId, 'notes_value': notes},
    );
  }

  Future<Map<String, dynamic>?> pendingAdminNotice() async {
    if (!isLive) return null;
    final rows = await _client!
        .from('admin_user_notices')
        .select('id, body, created_at')
        .isFilter('acknowledged_at', null)
        .order('created_at')
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> acknowledgeAdminNotice(String noticeId) async {
    if (!isLive) return;
    await _client!.rpc(
      'acknowledge_admin_user_notice',
      params: {'notice_id_value': noticeId},
    );
  }

  Future<List<Map<String, dynamic>>> adminUsers() async {
    if (!isLive) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('profiles')
          .select(
            'id, first_name, city, role, status, profile_completed_at, created_at',
          )
          .order('created_at', ascending: false),
    );
  }

  Future<Map<String, dynamic>> adminUserDetails(String userId) async {
    if (!isLive) return const {};
    final value = await _client!.rpc(
      'admin_user_details',
      params: {'user_id_value': userId},
    );
    return Map<String, dynamic>.from(value as Map);
  }

  /// Dedicated read-only RPCs restrict access to the single approved test account.
  Future<List<Map<String, dynamic>>> adminTestChats({
    String? conversationId,
    int offset = 0,
  }) async {
    if (!isLive) return [];
    final result = await _client!.rpc(
      'admin_test_account_chats',
      params: {'conversation_id_value': conversationId, 'offset_value': offset},
    );
    return List<Map<String, dynamic>>.from(result as List);
  }

  Future<List<Map<String, dynamic>>> adminProfiles() async {
    if (!isLive) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('profiles')
          .select(
            'id, first_name, city, country_name, status, is_discoverable, '
            'is_verified, is_photo_verified, profile_completed_at, created_at',
          )
          .order('created_at', ascending: false)
          .limit(300),
    );
  }

  Future<List<Map<String, dynamic>>> adminPhotos() async {
    if (!isLive) return [];
    final rows = List<Map<String, dynamic>>.from(
      await _client!
          .from('profile_photos')
          .select(
            'id, user_id, storage_path, is_primary, is_verified, '
            'moderation_status, created_at',
          )
          .order('created_at', ascending: false)
          .limit(300),
    );
    return Future.wait(
      rows.map((row) async {
        final photo = Map<String, dynamic>.from(row);
        photo['url'] = await _signedUrl(
          'profile-media',
          row['storage_path'] as String,
        );
        return photo;
      }),
    );
  }

  Future<bool> myProfileUnderReview() async {
    if (!isLive) return false;
    return await _client!.rpc('my_profile_under_review') as bool? ?? false;
  }

  Future<void> adminVerifyPhoto(String photoId) async {
    if (!isLive) return;
    await _client!
        .from('profile_photos')
        .update({'is_verified': true})
        .eq('id', photoId);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'photo_verified',
      'target_type': 'photo',
      'target_id': photoId,
    });
  }

  Future<List<Map<String, dynamic>>> adminSubscriptions({
    String search = '',
  }) async {
    if (!isLive) return [];
    final rows = await _client!.rpc(
      'admin_billing_subscriptions',
      params: {'search_value': search},
    );
    return (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  Future<void> grantBillingSubscription(
    String userId,
    String tier, {
    required DateTime expiresAt,
    required String reason,
    String? targetId,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_grant_billing_subscription',
      params: {
        'user_id_value': userId,
        'tier_value': tier,
        'expires_at_value': expiresAt.toUtc().toIso8601String(),
        'reason_value': reason,
        'target_id_value': targetId,
      },
    );
  }

  Future<List<Map<String, dynamic>>> adminPayments() async {
    if (!isLive) return [];
    try {
      final rows = await _client!.rpc('admin_billing_transactions');
      return List<Map<String, dynamic>>.from(
        (rows as List).map((r) => Map<String, dynamic>.from(r as Map)),
      );
    } on PostgrestException catch (error) {
      if (!const {'PGRST202', '42883'}.contains(error.code)) rethrow;
    }
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('payment_transactions')
          .select(
            'id, user_id, provider, product_id, tier, event_type, status, '
            'amount_minor, currency_code, environment, created_at, order_id:provider_transaction_id',
          )
          .order('created_at', ascending: false)
          .limit(300),
    );
  }

  Future<Map<String, dynamic>> adminBillingMaintenance() async {
    if (!isLive) return const {};
    final result = await _client!.rpc('admin_billing_maintenance');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> adminGooglePlayDiagnostic() async {
    if (!isLive) return const {};
    final result = await _client!.functions.invoke('google-play-diagnostics');
    if (result.status != 200 || result.data is! Map) {
      throw StateError('Google Play diagnostic unavailable');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> setPlatinumBenefitPolicy(String policy) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_set_platinum_benefit_policy',
      params: {'policy_value': policy},
    );
  }

  Future<Map<String, dynamic>> platinumBenefits() async {
    if (!isLive) {
      return const {'boosts': 0, 'super_likes': 0, 'boost_seconds': 1800};
    }
    final value = await _client!.rpc('my_platinum_benefits');
    return Map<String, dynamic>.from(value as Map);
  }

  Future<void> activatePlatinumBoost(String requestId) async {
    if (!isLive) return;
    await _client!.rpc(
      'activate_my_platinum_boost',
      params: {'request_id_value': requestId},
    );
  }

  Future<List<Map<String, dynamic>>> adminBillingPromotions() async {
    if (!isLive) return const [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('billing_promotions')
          .select()
          .order('created_at', ascending: false),
    );
  }

  Future<void> saveBillingPromotion({
    String? id,
    required String name,
    required String productId,
    required int originalAmountMinor,
    required int promotionalAmountMinor,
    required String stripePriceId,
    required DateTime startsAt,
    required DateTime endsAt,
    required bool enabled,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_save_billing_promotion',
      params: {
        'promotion_id_value': id,
        'name_value': name,
        'product_id_value': productId,
        'original_amount_minor_value': originalAmountMinor,
        'promotional_amount_minor_value': promotionalAmountMinor,
        'currency_code_value': 'CAD',
        'stripe_price_id_value': stripePriceId,
        'starts_at_value': startsAt.toUtc().toIso8601String(),
        'ends_at_value': endsAt.toUtc().toIso8601String(),
        'is_enabled_value': enabled,
      },
    );
  }

  Future<List<Map<String, dynamic>>> synchronizeStripeCatalog() async {
    if (!isLive) return const [];
    final response = await _client!.functions.invoke(
      'sync-stripe-catalog',
      body: const {},
    );
    if (response.status < 200 || response.status >= 300) {
      throw StateError('Stripe catalog synchronization failed.');
    }
    final data = response.data;
    final products = data is Map ? data['products'] : null;
    if (products is! List) {
      throw StateError('Stripe returned an invalid catalog response.');
    }
    return products
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> adminRecoveryRequests() async {
    if (!isLive) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('account_deletion_requests')
          .select('id, user_id, status, requested_at, scheduled_for')
          .order('requested_at', ascending: false)
          .limit(300),
    );
  }

  Future<Map<String, int>> adminDashboardStatistics() async {
    if (!isLive) return const {};
    final value = await _client!.rpc('admin_dashboard_statistics');
    final map = Map<String, dynamic>.from(value as Map);
    return map.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  Future<Map<String, int>> adminUsageStatistics(
    DateTime start,
    DateTime end,
  ) async {
    if (!isLive) return const {};
    final value = await _client!.rpc(
      'admin_usage_statistics',
      params: {
        'start_at': start.toUtc().toIso8601String(),
        'end_at': end.toUtc().toIso8601String(),
      },
    );
    final map = Map<String, dynamic>.from(value as Map);
    return map.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  Future<int> sendGlobalNotification(String title, String body) async {
    if (!isLive) return 0;
    final result = await _client!.rpc(
      'admin_send_global_notification',
      params: {'title_value': title, 'body_value': body},
    );
    return (result as num).toInt();
  }

  Future<void> restoreAccount(String userId, {String? reason}) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_restore_account',
      params: {'user_id_value': userId, 'reason_value': reason},
    );
  }

  Future<Map<String, dynamic>> adminDeleteAccount(
    String userId, {
    required bool immediate,
    String? reason,
  }) async {
    if (!isLive) return const {};
    try {
      final response = await _client!.functions.invoke(
        'admin-delete-account',
        body: {
          'action': 'delete',
          'userId': userId,
          'timing': immediate ? 'immediate' : 'scheduled',
          'reason': reason,
        },
      );
      return Map<String, dynamic>.from(
        response.data as Map? ?? const <String, dynamic>{},
      );
    } on FunctionException catch (error) {
      final details = error.details;
      final body = details is Map
          ? Map<String, dynamic>.from(details)
          : const <String, dynamic>{};
      throw AdminAccountDeletionException(
        body['code'] as String? ?? 'admin_account_deletion_failed',
        body['message'] as String? ??
            'The account deletion service is unavailable.',
      );
    }
  }

  Future<void> setManualSubscription(
    String userId,
    String tier, {
    required bool active,
    String? reason,
  }) async {
    if (!isLive) return;
    await _client!.rpc(
      'admin_set_manual_subscription',
      params: {
        'user_id_value': userId,
        'tier_value': tier,
        'active_value': active,
        'reason_value': reason,
      },
    );
  }

  Future<void> setAccountStatus(String userId, String status) async {
    if (!isLive) return;
    await _client!.from('profiles').update({'status': status}).eq('id', userId);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'account_$status',
      'target_type': 'user',
      'target_id': userId,
    });
  }

  Future<List<Map<String, dynamic>>> adminAuditLog() async {
    if (!isLive) return [];
    return List<Map<String, dynamic>>.from(
      await _client!
          .from('admin_actions')
          .select()
          .order('created_at', ascending: false)
          .limit(200),
    );
  }

  Stream<List<MapLovNotification>> watchNotifications() {
    if (!isLive) {
      return Stream<List<MapLovNotification>>.multi((controller) {
        controller.add(List.unmodifiable(_demoNotifications));
        final subscription = _demoNotificationStream.stream.listen(
          controller.add,
        );
        controller.onCancel = subscription.cancel;
      });
    }
    return _client!
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', currentUserId!)
        .order('created_at', ascending: false)
        .map(
          (rows) => rows
              .map(
                (row) => MapLovNotification(
                  id: row['id'] as String,
                  title: row['title'] as String,
                  body: row['body'] as String,
                  kind: row['kind'] as String,
                  createdAt: DateTime.parse(row['created_at'] as String),
                  isRead: row['read_at'] != null,
                  entityType: row['entity_type'] as String?,
                  entityId: row['entity_id'] as String?,
                  archived: row['archived_at'] != null,
                  data: Map<String, dynamic>.from(
                    row['data'] as Map? ?? const {},
                  ),
                ),
              )
              .where((item) => !item.archived)
              .toList(),
        );
  }

  Future<void> markNotificationsRead() async {
    if (!isLive) {
      for (var i = 0; i < _demoNotifications.length; i++) {
        final item = _demoNotifications[i];
        _demoNotifications[i] = MapLovNotification(
          id: item.id,
          title: item.title,
          body: item.body,
          kind: item.kind,
          createdAt: item.createdAt,
          isRead: true,
          entityType: item.entityType,
          entityId: item.entityId,
          archived: item.archived,
        );
      }
      _demoNotificationStream.add(List.unmodifiable(_demoNotifications));
      return;
    }
    await _client!
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', currentUserId!)
        .isFilter('read_at', null);
  }

  Future<void> markNotificationRead(String id) async {
    if (!isLive) {
      final index = _demoNotifications.indexWhere((item) => item.id == id);
      if (index >= 0) {
        final item = _demoNotifications[index];
        _demoNotifications[index] = MapLovNotification(
          id: item.id,
          title: item.title,
          body: item.body,
          kind: item.kind,
          createdAt: item.createdAt,
          isRead: true,
          entityType: item.entityType,
          entityId: item.entityId,
          archived: item.archived,
        );
        _demoNotificationStream.add(List.unmodifiable(_demoNotifications));
      }
      return;
    }
    await _client!
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('user_id', currentUserId!);
  }

  Future<void> archiveNotification(String id) async {
    if (!isLive) {
      _demoNotifications.removeWhere((item) => item.id == id);
      _demoNotificationStream.add(List.unmodifiable(_demoNotifications));
      return;
    }
    await _client!
        .from('notifications')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('user_id', currentUserId!);
  }

  Future<void> deleteNotification(String id) async {
    if (!isLive) {
      _demoNotifications.removeWhere((item) => item.id == id);
      _demoNotificationStream.add(List.unmodifiable(_demoNotifications));
      return;
    }
    await _client!
        .from('notifications')
        .delete()
        .eq('id', id)
        .eq('user_id', currentUserId!);
  }

  Future<Map<String, bool>> notificationPreferences() async {
    const defaults = {
      'messages': true,
      'friend_requests': true,
      'post_activity': true,
      'garden_requests': true,
      'compatibility_suggestions': false,
      'marketing': false,
      'security': true,
      'push_enabled': true,
      'in_app_enabled': true,
      'email_important': true,
      'quiet_hours_enabled': false,
    };
    if (!isLive) return defaults;
    final row = await _client!
        .from('notification_preferences')
        .select()
        .eq('user_id', currentUserId!)
        .maybeSingle();
    if (row == null) return defaults;
    return {
      for (final key in defaults.keys) key: row[key] as bool? ?? defaults[key]!,
    };
  }

  Future<void> saveNotificationPreferences(Map<String, bool> values) async {
    if (!isLive) return;
    await _client!.from('notification_preferences').upsert({
      'user_id': currentUserId!,
      ...values,
    });
  }

  Future<Map<String, dynamic>?> currentAccount() async {
    if (!isLive) return {'status': 'active', 'role': 'user'};
    return _client!
        .from('profiles')
        .select('status, role, profile_completed_at')
        .eq('id', currentUserId!)
        .maybeSingle();
  }

  Future<Map<String, dynamic>> exportMyData() async {
    if (!isLive) {
      return {
        'generated_at': DateTime.now().toUtc().toIso8601String(),
        'profile': {'id': 'demo', 'first_name': 'Demo user'},
        'notice': 'Demo export. No server data was accessed.',
      };
    }
    final value = await _client!.rpc('export_my_data');
    return Map<String, dynamic>.from(value as Map);
  }

  Future<SubscriptionInfo> subscriptionInfo() async {
    if (!isLive) return const SubscriptionInfo();
    final rows = await _client!
        .from('subscriptions')
        .select()
        .eq('user_id', currentUserId!)
        .order('created_at', ascending: false);
    final subscriptions = List<Map<String, dynamic>>.from(rows);
    final paymentRows = await _client!
        .from('payment_transactions')
        .select(
          'id, provider, provider_transaction_id, product_id, tier, '
          'event_type, status, amount_minor, currency_code, period_start, '
          'period_end, environment, created_at',
        )
        .eq('user_id', currentUserId!)
        .order('created_at', ascending: false)
        .limit(200);
    final history = List<Map<String, dynamic>>.from(paymentRows);
    const tierRanks = {
      'free': 0,
      'plus': 1,
      'elite': 2,
      'vip': 2,
      'platinum': 3,
    };
    final validSubscriptions =
        subscriptions.where((item) {
          final end = DateTime.tryParse(
            item['current_period_end'] as String? ?? '',
          );
          final start = DateTime.tryParse(
            item['current_period_start'] as String? ?? '',
          );
          return const {'active', 'cancelled'}.contains(item['status']) &&
              (end == null || end.isAfter(DateTime.now())) &&
              (start == null || !start.isAfter(DateTime.now())) &&
              (item['is_current'] == true ||
                  (item['provider'] == 'manual' &&
                      (item['receipt_metadata'] as Map?)?['purpose'] ==
                          'administrative_grant') ||
                  const {
                    'google',
                    'apple',
                    'stripe',
                    'paypal',
                    'flutterwave',
                  }.contains(item['provider']));
        }).toList()..sort(
          (a, b) =>
              (tierRanks[b['tier']] ?? 0).compareTo(tierRanks[a['tier']] ?? 0),
        );
    var current = validSubscriptions.firstOrNull;
    var baseTier = current?['tier'] as String? ?? 'free';
    var effectiveTier = baseTier;
    var isPromotionalVip = false;
    var promotionActive = false;
    var promotionMemberCount = 0;
    var promotionThreshold = 1000;
    try {
      final value = await _client!.rpc('my_subscription_entitlement');
      final entitlement = Map<String, dynamic>.from(value as Map);
      baseTier = entitlement['base_tier'] as String? ?? baseTier;
      effectiveTier = entitlement['effective_tier'] as String? ?? baseTier;
      isPromotionalVip = entitlement['is_promotional_vip'] as bool? ?? false;
      promotionActive = entitlement['promotion_active'] as bool? ?? false;
      promotionMemberCount =
          (entitlement['registered_count'] as num?)?.toInt() ?? 0;
      promotionThreshold =
          (entitlement['member_threshold'] as num?)?.toInt() ?? 1000;
    } on PostgrestException {
      // Backward-compatible fallback while the additive migration is being
      // deployed. Paid subscription data remains authoritative.
    }
    current = validSubscriptions
        .where((item) => item['tier'] == baseTier)
        .firstOrNull;
    return SubscriptionInfo(
      tier: effectiveTier,
      baseTier: baseTier,
      status: current?['status'] as String? ?? 'active',
      provider: current?['provider'] as String?,
      renewsAt: DateTime.tryParse(
        current?['current_period_end'] as String? ?? '',
      ),
      autoRenewEnabled: current?['auto_renew_enabled'] as bool? ?? false,
      history: history,
      isPromotionalVip: isPromotionalVip,
      promotionActive: promotionActive,
      promotionMemberCount: promotionMemberCount,
      promotionThreshold: promotionThreshold,
      sourceMetadata: Map<String, dynamic>.from(
        current?['receipt_metadata'] as Map? ?? const {},
      ),
    );
  }

  Future<BillingPurchaseSummary> purchaseSummary(
    String productId,
    Map<String, dynamic>? verified,
  ) async {
    final description = BillingProductPresentation(productId);
    Map<String, dynamic>? purchase;
    Map<String, dynamic>? membership;
    if (isLive && verified?['purchaseId'] is String) {
      purchase = await _client!
          .from('one_time_purchases')
          .select('product_id,quantity,duration_seconds,starts_at,expires_at')
          .eq('id', verified!['purchaseId'])
          .eq('user_id', currentUserId!)
          .maybeSingle();
    }
    if (isLive && verified?['subscriptionId'] is String) {
      membership = await _client!
          .from('subscriptions')
          .select(
            'product_id,tier,current_period_start,current_period_end,auto_renew_enabled,base_plan:receipt_metadata->>base_plan_id',
          )
          .eq('id', verified!['subscriptionId'])
          .eq('user_id', currentUserId!)
          .maybeSingle();
    }
    String? country;
    if (isLive && description.kind == BillingProductKind.countryPass) {
      final profile = await _client!
          .from('profiles')
          .select('country_name')
          .eq('id', currentUserId!)
          .maybeSingle();
      country = profile?['country_name'] as String?;
    }
    int? balance;
    if (isLive && description.kind == BillingProductKind.superLikes) {
      final row = await _client!
          .from('user_consumable_balances')
          .select('super_likes_balance')
          .eq('user_id', currentUserId!)
          .maybeSingle();
      balance = (row?['super_likes_balance'] as num?)?.toInt();
    }
    return BillingPurchaseSummary(
      productId:
          purchase?['product_id'] as String? ??
          membership?['product_id'] as String? ??
          productId,
      tier: membership?['tier'] as String?,
      country: country,
      autoRenew: membership?['auto_renew_enabled'] as bool?,
      months: CommercialCatalog.offers
          .where(
            (o) =>
                o.playProductId == productId &&
                o.playBasePlanId == membership?['base_plan'],
          )
          .firstOrNull
          ?.months,
      grantedUnits: (purchase?['quantity'] as num?)?.toInt(),
      durationSeconds: (purchase?['duration_seconds'] as num?)?.toInt(),
      balance: balance,
      startsAt: DateTime.tryParse(
        '${purchase?['starts_at'] ?? membership?['current_period_start'] ?? ''}',
      ),
      expiresAt: DateTime.tryParse(
        '${purchase?['expires_at'] ?? membership?['current_period_end'] ?? ''}',
      ),
    );
  }

  Future<List<Map<String, dynamic>>> oneTimePurchases() async {
    if (!isLive) return const [];
    try {
      final rows = await _client!
          .from('one_time_purchases')
          .select(
            'id, product_id, product_kind, provider, quantity, starts_at, '
            'expires_at, created_at',
          )
          .eq('user_id', currentUserId!)
          .order('created_at', ascending: false)
          .limit(100);
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> activePaymentEntitlements() async {
    if (!isLive) return const [];
    try {
      final rows = await _client!
          .from('payment_entitlements')
          .select('id, entitlement_kind, product_id, starts_at, expires_at')
          .eq('user_id', currentUserId!)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('expires_at');
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException {
      return const [];
    }
  }

  Future<int> superLikesBalance() async {
    if (!isLive) return 0;
    final benefits = await platinumBenefits();
    if (benefits['total_super_likes'] is num) {
      return (benefits['total_super_likes'] as num).toInt();
    }
    final row = await _client!
        .from('user_consumable_balances')
        .select('super_likes_balance')
        .eq('user_id', currentUserId!)
        .maybeSingle();
    return (row?['super_likes_balance'] as num?)?.toInt() ?? 0;
  }

  Future<bool> hasActivePaymentEntitlement(String kind) async {
    final rows = await activePaymentEntitlements();
    return rows.any((row) => row['entitlement_kind'] == kind);
  }

  Future<List<Map<String, dynamic>>> activeBillingPromotions() async {
    if (!isLive) return const [];
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final rows = await _client!
          .from('billing_promotions')
          .select(
            'id, name, product_id, original_amount_minor, '
            'promotional_amount_minor, currency_code, starts_at, ends_at',
          )
          .eq('is_enabled', true)
          .lte('starts_at', now)
          .gt('ends_at', now)
          .order('promotional_amount_minor');
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException {
      return const [];
    }
  }

  Future<void> recordProfileView(String profileId) async {
    if (!isLive || profileId == currentUserId) return;
    await _client!.from('profile_views').insert({
      'viewer_id': currentUserId!,
      'viewed_id': profileId,
    });
  }

  Future<List<UserProfile>> profileVisitors() async {
    if (!isLive) return mockProfiles.take(2).toList();
    final rows = await _client!
        .from('profile_views')
        .select('viewer_id, viewed_at')
        .eq('viewed_id', currentUserId!)
        .order('viewed_at', ascending: false)
        .limit(100);
    final result = <UserProfile>[];
    final seen = <String>{};
    for (final row in rows) {
      final id = row['viewer_id'] as String;
      if (seen.add(id)) {
        final profile = await getProfile(id);
        if (profile != null) result.add(profile);
      }
    }
    return result;
  }

  Future<Map<String, int>> profileStatistics() async {
    if (!isLive) {
      return const {'views': 24, 'likes': 8, 'matches': 3, 'messages': 4};
    }
    final views = await _client!
        .from('profile_views')
        .select('viewer_id')
        .eq('viewed_id', currentUserId!);
    final likes = await _client!
        .from('profile_likes')
        .select('liker_id')
        .eq('liked_id', currentUserId!);
    final matches = await _client!
        .from('matches')
        .select('id')
        .or('user_a.eq.$currentUserId,user_b.eq.$currentUserId');
    final conversations = await _client!
        .from('conversation_members')
        .select('conversation_id')
        .eq('user_id', currentUserId!);
    return {
      'views': views.length,
      'likes': likes.length,
      'matches': matches.length,
      'messages': conversations.length,
    };
  }

  Future<Map<String, int>> adminMetrics() async {
    if (!isLive) return const {'reports': 0, 'review': 0, 'users': 0};
    final reports = await _client!.from('reports').select('id, status');
    final users = await _client!.from('profiles').select('id');
    return {
      'reports': reports.where((item) => item['status'] == 'open').length,
      'review': reports
          .where((item) => item['status'] == 'under_review')
          .length,
      'users': users.length,
    };
  }

  Future<void> verifyProfile(String userId, {bool photo = false}) async {
    if (!isLive) return;
    await _client!
        .from('profiles')
        .update({photo ? 'is_photo_verified' : 'is_verified': true})
        .eq('id', userId);
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': photo ? 'photo_verified' : 'profile_verified',
      'target_type': 'user',
      'target_id': userId,
    });
  }

  Future<void> adminRemoveContent(String type, String id) async {
    if (!isLive) return;
    if (type == 'post') {
      await _client!
          .from('posts')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id);
    } else if (type == 'comment') {
      await _client!
          .from('post_comments')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id);
    } else if (type == 'photo') {
      await _client!.from('profile_photos').delete().eq('id', id);
    } else if (type == 'message') {
      await _client!
          .from('messages')
          .update({
            'body': null,
            'media_path': null,
            'deleted_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', id);
    }
    await _client!.from('admin_actions').insert({
      'admin_id': currentUserId!,
      'action': 'content_removed',
      'target_type': type,
      'target_id': id,
    });
  }

  UserProfile _profileFromDiscoverItem(
    Map<String, dynamic> row,
    Map<String, String> signedByPath,
    Map<String, bool> verifiedByPhotoId,
    Map<String, bool> faceVerifiedByProfileId,
  ) {
    final primary = Map<String, dynamic>.from(
      row['primary_photo'] as Map? ?? const <String, dynamic>{},
    );
    final popular = Map<String, dynamic>.from(
      row['popular_photo'] as Map? ?? const <String, dynamic>{},
    );
    final primaryPath = primary['storage_path'] as String?;
    final primaryUrl = primaryPath == null ? null : signedByPath[primaryPath];
    if (primaryUrl == null) {
      throw StateError('A Discover profile photo could not be loaded.');
    }
    final photoUrls = <String>[primaryUrl];
    final photoIds = <String>[primary['id'] as String];
    final photoVerifiedFlags = <bool>[
      verifiedByPhotoId[primary['id'] as String] ?? false,
    ];
    final likeCounts = <int>[(primary['likes'] as num?)?.toInt() ?? 0];
    final superLikeCounts = <int>[
      (primary['super_likes'] as num?)?.toInt() ?? 0,
    ];
    final commentCounts = <int>[(primary['comments'] as num?)?.toInt() ?? 0];
    final photoCreatedAts = <DateTime?>[
      DateTime.tryParse(primary['created_at'] as String? ?? ''),
    ];
    final popularId = popular['id'] as String?;
    final popularPath = popular['storage_path'] as String?;
    final popularUrl = popularPath == null ? null : signedByPath[popularPath];
    if (popularId != null &&
        popularId != photoIds.first &&
        popularUrl != null) {
      photoUrls.add(popularUrl);
      photoIds.add(popularId);
      photoVerifiedFlags.add(verifiedByPhotoId[popularId] ?? false);
      likeCounts.add((popular['likes'] as num?)?.toInt() ?? 0);
      superLikeCounts.add((popular['super_likes'] as num?)?.toInt() ?? 0);
      commentCounts.add((popular['comments'] as num?)?.toInt() ?? 0);
      photoCreatedAts.add(
        DateTime.tryParse(popular['created_at'] as String? ?? ''),
      );
    }
    final birth = DateTime.tryParse(row['date_of_birth'] as String? ?? '');
    final now = DateTime.now();
    final age = birth == null
        ? 18
        : now.year -
              birth.year -
              ((now.month < birth.month ||
                      (now.month == birth.month && now.day < birth.day))
                  ? 1
                  : 0);
    return UserProfile(
      id: row['id'] as String,
      name: row['first_name'] as String? ?? 'MapLov member',
      age: age,
      city: row['city'] as String? ?? '',
      country: row['country_name'] as String? ?? '',
      region: row['residence_region'] as String? ?? '',
      countryId: row['residence_country_id'] as String? ?? '',
      regionId: row['residence_region_id'] as String? ?? '',
      cityId: row['residence_city_id'] as String? ?? '',
      originCountry: row['origin_country_name'] as String? ?? '',
      originRegion: row['origin_region'] as String? ?? '',
      originCity: row['origin_city'] as String? ?? '',
      originCountryId: row['origin_country_id'] as String? ?? '',
      originRegionId: row['origin_region_id'] as String? ?? '',
      originCityId: row['origin_city_id'] as String? ?? '',
      compatibilityScore: (row['compatibility_score'] as num?)?.toInt() ?? 80,
      compatibilityBreakdown: Map<String, dynamic>.from(
        row['compatibility_breakdown'] as Map? ?? const {},
      ),
      imagePath: primaryUrl,
      photoUrls: photoUrls,
      photoIds: photoIds,
      photoVerifiedFlags: photoVerifiedFlags,
      photoLikeCounts: likeCounts,
      photoSuperLikeCounts: superLikeCounts,
      photoCommentCounts: commentCounts,
      photoCreatedAts: photoCreatedAts,
      photoDisplayStyle: row['photo_display_style'] == 'social'
          ? PhotoDisplayStyle.social
          : PhotoDisplayStyle.profileDetails,
      profession: row['profession'] as String? ?? 'MapLov member',
      distanceKm: (row['distance_km'] as num?)?.round() ?? 5,
      isOnline: row['is_online'] as bool? ?? false,
      isNew: row['is_new'] as bool? ?? false,
      bio: row['bio'] as String? ?? '',
      isVerified: row['is_verified'] as bool? ?? false,
      isFaceVerified: faceVerifiedByProfileId[row['id'] as String] ?? false,
      isVip: row['is_vip'] as bool? ?? false,
      isPlatinum: row['is_platinum'] as bool? ?? false,
      gender: row['gender'] as String? ?? '',
      languages: List<String>.from(row['spoken_languages'] ?? const []),
      relationshipGoal: row['relationship_goal'] as String? ?? '',
      interests: List<String>.from(row['interest_slugs'] ?? const []),
      religion: row['religion'] as String? ?? '',
      bodyType: row['body_type'] as String? ?? '',
      eyeColor: row['eye_color'] as String? ?? '',
      hairColor: row['hair_color'] as String? ?? '',
      heightCm: (row['height_cm'] as num?)?.toInt(),
      childrenPreference: row['children_preference'] as String? ?? '',
      relationshipStatus: row['relationship_status'] as String? ?? '',
      educationLevel: row['education_level'] as String? ?? '',
      beardStyle: row['beard_style'] as String? ?? '',
      smokingStatus: row['smoking_status'] as String? ?? '',
      incomeLevel: row['income_level'] as String? ?? '',
      isPhotoVerified: row['is_photo_verified'] as bool? ?? false,
      allowsInternationalDiscovery:
          row['allow_international_discovery'] as bool? ?? true,
      showsOriginOnProfile: row['show_origin_on_profile'] as bool? ?? true,
      likedByMe: row['liked_by_me'] as bool? ?? false,
      lastActiveAt: DateTime.tryParse(row['last_active_at'] as String? ?? ''),
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
      arrivalCountry: row['arrival_country'] as String? ?? '',
      arrivalRegion: row['arrival_region'] as String? ?? '',
      arrivalCity: row['arrival_city'] as String? ?? '',
      arrivalMonth: DateTime.tryParse(row['arrival_month'] as String? ?? ''),
    );
  }

  Future<UserProfile> _profileFromRow(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    var isVip = false;
    var isPlatinum = row['is_platinum'] == true;
    try {
      isVip =
          await _client!.rpc('is_vip_profile', params: {'target_user': id})
              as bool? ??
          false;
    } on PostgrestException {
      // Remains compatible while the additive subscription migration deploys.
    }
    try {
      final badge = await _client!.rpc(
        'profile_membership_badge',
        params: {'target_user': id},
      );
      isPlatinum = badge == 'platinum';
      isVip = isPlatinum || badge == 'vip' || badge == 'elite';
    } on PostgrestException {
      // Existing backend remains compatible during staged migration rollout.
    }
    final photos = await _client!
        .from('profile_photos')
        .select(
          'id, storage_path, is_primary, is_verified, created_at, photo_likes(count), '
          'photo_super_likes(count), photo_comments(count)',
        )
        .eq('user_id', id)
        .eq('moderation_status', 'visible')
        .order('is_primary', ascending: false)
        .order('display_order');
    final urls = <String>[];
    final photoIds = <String>[];
    final photoVerifiedFlags = <bool>[];
    final likeCounts = <int>[];
    final superLikeCounts = <int>[];
    final commentCounts = <int>[];
    final photoCreatedAts = <DateTime?>[];
    for (final photo in photos) {
      photoIds.add(photo['id'] as String);
      photoVerifiedFlags.add(photo['is_verified'] == true);
      likeCounts.add(_embeddedCount(photo['photo_likes']));
      superLikeCounts.add(_embeddedCount(photo['photo_super_likes']));
      commentCounts.add(_embeddedCount(photo['photo_comments']));
      photoCreatedAts.add(
        DateTime.tryParse(photo['created_at'] as String? ?? ''),
      );
      urls.add(
        await _signedUrl('profile-media', photo['storage_path'] as String),
      );
    }
    final birth = DateTime.tryParse(row['date_of_birth'] as String? ?? '');
    final now = DateTime.now();
    final age =
        row['age'] as int? ??
        (birth == null
            ? 18
            : now.year -
                  birth.year -
                  ((now.month < birth.month ||
                          (now.month == birth.month && now.day < birth.day))
                      ? 1
                      : 0));
    final style = row['photo_display_style'] == 'social'
        ? PhotoDisplayStyle.social
        : PhotoDisplayStyle.profileDetails;
    final lastActive = DateTime.tryParse(
      row['last_active_at'] as String? ?? '',
    );
    final createdAt = DateTime.tryParse(row['created_at'] as String? ?? '');
    final presenceIsFresh =
        lastActive != null && now.difference(lastActive).inMinutes < 3;
    final presenceFlag = row['is_online'] as bool? ?? false;
    final showOnline =
        row['show_online_status'] as bool? ?? row.containsKey('is_online');
    return UserProfile(
      id: id,
      name: row['first_name'] as String? ?? 'MapLov member',
      age: age,
      city: row['city'] as String? ?? '',
      country: row['country_name'] as String? ?? '',
      region: row['residence_region'] as String? ?? '',
      countryId: row['residence_country_id'] as String? ?? '',
      regionId: row['residence_region_id'] as String? ?? '',
      cityId: row['residence_city_id'] as String? ?? '',
      originCountry: row['origin_country_name'] as String? ?? '',
      originRegion: row['origin_region'] as String? ?? '',
      originCity: row['origin_city'] as String? ?? '',
      originCountryId: row['origin_country_id'] as String? ?? '',
      originRegionId: row['origin_region_id'] as String? ?? '',
      originCityId: row['origin_city_id'] as String? ?? '',
      compatibilityScore: 80,
      imagePath: urls.isEmpty ? '' : urls.first,
      photoUrls: urls,
      photoIds: photoIds,
      photoVerifiedFlags: photoVerifiedFlags,
      photoLikeCounts: likeCounts,
      photoSuperLikeCounts: superLikeCounts,
      photoCommentCounts: commentCounts,
      photoCreatedAts: photoCreatedAts,
      photoDisplayStyle: style,
      profession: row['profession'] as String? ?? 'MapLov member',
      distanceKm: ((row['distance_km'] as num?)?.round() ?? 5),
      isOnline: showOnline && presenceFlag && presenceIsFresh,
      isNew:
          createdAt?.isAfter(now.subtract(const Duration(days: 28))) ?? false,
      bio: row['bio'] as String? ?? '',
      isVerified: row['is_verified'] as bool? ?? false,
      isFaceVerified: row['face_verified_at'] != null,
      isVip: isVip,
      isPlatinum: isPlatinum,
      gender: row['gender'] as String? ?? '',
      languages: List<String>.from(row['spoken_languages'] ?? const []),
      relationshipGoal: row['relationship_goal'] as String? ?? '',
      interests: List<String>.from(row['interest_slugs'] ?? const []),
      religion: row['religion'] as String? ?? '',
      bodyType: row['body_type'] as String? ?? '',
      eyeColor: row['eye_color'] as String? ?? '',
      hairColor: row['hair_color'] as String? ?? '',
      heightCm: row['height_cm'] as int?,
      childrenPreference: row['children_preference'] as String? ?? '',
      relationshipStatus: row['relationship_status'] as String? ?? '',
      educationLevel: row['education_level'] as String? ?? '',
      beardStyle: row['beard_style'] as String? ?? '',
      smokingStatus: row['smoking_status'] as String? ?? '',
      incomeLevel: row['income_level'] as String? ?? '',
      isPhotoVerified: row['is_photo_verified'] as bool? ?? false,
      allowsInternationalDiscovery:
          row['allow_international_discovery'] as bool? ?? true,
      showsOriginOnProfile: row['show_origin_on_profile'] as bool? ?? true,
      lastActiveAt: lastActive,
      createdAt: createdAt,
    );
  }

  Future<List<R>> _mapInBatches<T, R>(
    Iterable<T> values,
    Future<R> Function(T value) mapper, {
    int batchSize = 8,
  }) async {
    final input = values.toList(growable: false);
    final result = <R>[];
    for (var start = 0; start < input.length; start += batchSize) {
      final proposedEnd = start + batchSize;
      final end = proposedEnd < input.length ? proposedEnd : input.length;
      result.addAll(await Future.wait(input.sublist(start, end).map(mapper)));
    }
    return result;
  }

  int _embeddedCount(dynamic value) {
    if (value is List && value.isNotEmpty) {
      final count = value.first is Map ? value.first['count'] : null;
      return (count as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  UserProfile _copyProfile(
    UserProfile value, {
    int? compatibilityScore,
    Map<String, dynamic>? compatibilityBreakdown,
    bool? likedByMe,
    int? distanceKm,
    String? arrivalCountry,
    String? arrivalRegion,
    String? arrivalCity,
    DateTime? arrivalMonth,
  }) => UserProfile(
    id: value.id,
    name: value.name,
    age: value.age,
    city: value.city,
    country: value.country,
    region: value.region,
    countryId: value.countryId,
    regionId: value.regionId,
    cityId: value.cityId,
    originCountry: value.originCountry,
    originRegion: value.originRegion,
    originCity: value.originCity,
    originCountryId: value.originCountryId,
    originRegionId: value.originRegionId,
    originCityId: value.originCityId,
    compatibilityScore: compatibilityScore ?? value.compatibilityScore,
    imagePath: value.imagePath,
    photoUrls: value.photoUrls,
    photoIds: value.photoIds,
    photoVerifiedFlags: value.photoVerifiedFlags,
    photoLikeCounts: value.photoLikeCounts,
    photoSuperLikeCounts: value.photoSuperLikeCounts,
    photoCommentCounts: value.photoCommentCounts,
    photoCreatedAts: value.photoCreatedAts,
    photoDisplayStyle: value.photoDisplayStyle,
    profession: value.profession,
    distanceKm: distanceKm ?? value.distanceKm,
    isOnline: value.isOnline,
    isNew: value.isNew,
    bio: value.bio,
    isVerified: value.isVerified,
    isFaceVerified: value.isFaceVerified,
    isVip: value.isVip,
    isPlatinum: value.isPlatinum,
    gender: value.gender,
    languages: value.languages,
    relationshipGoal: value.relationshipGoal,
    interests: value.interests,
    religion: value.religion,
    bodyType: value.bodyType,
    eyeColor: value.eyeColor,
    hairColor: value.hairColor,
    heightCm: value.heightCm,
    childrenPreference: value.childrenPreference,
    relationshipStatus: value.relationshipStatus,
    educationLevel: value.educationLevel,
    beardStyle: value.beardStyle,
    smokingStatus: value.smokingStatus,
    incomeLevel: value.incomeLevel,
    isPhotoVerified: value.isPhotoVerified,
    allowsInternationalDiscovery: value.allowsInternationalDiscovery,
    showsOriginOnProfile: value.showsOriginOnProfile,
    compatibilityBreakdown:
        compatibilityBreakdown ?? value.compatibilityBreakdown,
    likedByMe: likedByMe ?? value.likedByMe,
    lastActiveAt: value.lastActiveAt,
    createdAt: value.createdAt,
    arrivalCountry: arrivalCountry ?? value.arrivalCountry,
    arrivalRegion: arrivalRegion ?? value.arrivalRegion,
    arrivalCity: arrivalCity ?? value.arrivalCity,
    arrivalMonth: arrivalMonth ?? value.arrivalMonth,
  );

  Future<MapLovMessage> _messageFromRow(
    Map<String, dynamic> row, {
    DateTime? otherReadAt,
    Map<String, dynamic>? replyRow,
    List<Map<String, String>> reactions = const [],
  }) async {
    String? mediaUrl;
    final path = row['media_path'] as String?;
    if (path != null) mediaUrl = await _signedUrl('chat-media', path);
    final createdAt = DateTime.parse(row['created_at'] as String);
    return MapLovMessage(
      id: row['id'] as String,
      senderId: row['sender_id'] as String,
      kind: row['kind'] as String,
      body: row['body'] as String?,
      mediaUrl: mediaUrl,
      createdAt: createdAt,
      deleted: row['deleted_at'] != null,
      replyToId: row['reply_to_id'] as String?,
      replyPreview: replyRow == null
          ? null
          : (replyRow['body'] as String?) ??
                (replyRow['deleted_at'] != null
                    ? 'Message supprimé'
                    : '[${replyRow['kind']}]'),
      reactions: reactions,
      read:
          row['sender_id'] == currentUserId &&
          otherReadAt != null &&
          !createdAt.isAfter(otherReadAt),
    );
  }

  Future<String> _signedUrl(String bucket, String path) =>
      _client!.storage.from(bucket).createSignedUrl(path, 3600);

  void _validateMedia(
    Uint8List bytes,
    String extension, {
    required Set<String> allowed,
    required int maxBytes,
  }) {
    final normalized = extension.toLowerCase().replaceAll('.', '');
    if (!allowed.contains(normalized)) {
      throw ArgumentError('Unsupported media format: $normalized');
    }
    if (bytes.isEmpty || bytes.lengthInBytes > maxBytes) {
      throw ArgumentError('The selected media file is empty or too large.');
    }
    final signatureMatches = switch (normalized) {
      'jpg' || 'jpeg' =>
        bytes.length >= 3 &&
            bytes[0] == 0xff &&
            bytes[1] == 0xd8 &&
            bytes[2] == 0xff,
      'png' =>
        bytes.length >= 8 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4e &&
            bytes[3] == 0x47,
      'webp' =>
        bytes.length >= 12 &&
            String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
            String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP',
      'm4a' =>
        bytes.length >= 12 &&
            String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp',
      'aac' =>
        bytes.length >= 2 &&
            bytes[0] == 0xff &&
            (bytes[1] == 0xf1 || bytes[1] == 0xf9),
      'mp3' =>
        bytes.length >= 3 &&
            (String.fromCharCodes(bytes.sublist(0, 3)) == 'ID3' ||
                (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0)),
      'ogg' =>
        bytes.length >= 4 &&
            String.fromCharCodes(bytes.sublist(0, 4)) == 'OggS',
      'pdf' =>
        bytes.length >= 5 &&
            String.fromCharCodes(bytes.sublist(0, 5)) == '%PDF-',
      'doc' || 'xls' || 'ppt' =>
        bytes.length >= 8 &&
            bytes[0] == 0xd0 &&
            bytes[1] == 0xcf &&
            bytes[2] == 0x11 &&
            bytes[3] == 0xe0 &&
            bytes[4] == 0xa1 &&
            bytes[5] == 0xb1 &&
            bytes[6] == 0x1a &&
            bytes[7] == 0xe1,
      'docx' || 'xlsx' || 'pptx' || 'zip' =>
        bytes.length >= 4 &&
            bytes[0] == 0x50 &&
            bytes[1] == 0x4b &&
            ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
                (bytes[2] == 0x05 && bytes[3] == 0x06)),
      'rtf' =>
        bytes.length >= 5 &&
            String.fromCharCodes(bytes.sublist(0, 5)) == '{\\rtf',
      'txt' || 'csv' => bytes.every((byte) => byte != 0),
      _ => false,
    };
    if (!signatureMatches) {
      throw ArgumentError('The file content does not match its extension.');
    }
  }
}
