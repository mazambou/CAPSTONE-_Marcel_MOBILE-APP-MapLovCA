import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/material.dart' as material show Text, TextDirection;
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import 'data/mock_data.dart';
import 'config/app_config.dart';
import 'config/auth_link_config.dart';
import 'models/user_profile.dart';
import 'models/platinum_contact.dart';
import 'routes/app_routes.dart';
import 'services/auth_service.dart';
import 'services/external_checkout_service.dart';
import 'services/geography_repository.dart';
import 'services/locale_service.dart';
import 'services/location_service.dart';
import 'services/maplov_repository.dart';
import 'services/purchase_service.dart';
import 'services/native_billing_controller.dart';
import 'services/billing_presentation.dart';
import 'services/billing_time.dart';
import 'shared/widgets/billing_countdown.dart';
import 'config/commercial_catalog.dart';
import 'services/reference_selfie_image.dart';
import 'services/usage_analytics_service.dart';
import 'shared/theme/app_colors.dart';

export 'models/user_profile.dart';
export 'services/locale_service.dart' show MapLovLocalizations;
export 'services/geography_repository.dart'
    show GeographyCity, GeographyCountry, GeographyRegion, GeographyRepository;
export 'services/maplov_repository.dart'
    show
        DiscoveryFilters,
        MapLovRepository,
        MatchItem,
        ProfileLikeResult,
        SubscriptionInfo;
import 'pages/onboarding/onboarding_page.dart';
import 'pages/splash/splash_page.dart';

part 'routes/app_router.dart';
part 'data/geography_data.dart';
part 'data/body_type_data.dart';
part 'pages/auth/login_page.dart';
part 'pages/auth/register_page.dart';
part 'pages/auth/age_gate_page.dart';
part 'pages/auth/delete_account_page.dart';
part 'pages/auth/forgot_password_page.dart';
part 'pages/auth/magic_link_page.dart';
part 'pages/auth/auth_callback_page.dart';
part 'pages/auth/reset_password_page.dart';
part 'pages/auth/verify_email_page.dart';
part 'pages/auth/registration_sms_fallback_page.dart';
part 'pages/auth/verify_phone_page.dart';
part 'pages/auth/widgets/auth_widgets.dart';
part 'pages/community/posts_page.dart';
part 'pages/community/create_post_page.dart';
part 'pages/community/friends_list_page.dart';
part 'pages/community/add_friends_page.dart';
part 'pages/community/post_details_page.dart';
part 'pages/discovery/discover_page.dart';
part 'pages/discovery/filter_page.dart';
part 'pages/discovery/near_me_page.dart';
part 'pages/home/home_page.dart';
part 'pages/matching/match_page.dart';
part 'pages/matching/likes_page.dart';
part 'pages/messaging/chat_page.dart';
part 'pages/messaging/platinum_contact_widgets.dart';
part 'pages/messaging/messages_page.dart';
part 'pages/premium/premium_page.dart';
part 'pages/premium/google_play_plans_page.dart';
part 'pages/premium/subscription_management_page.dart';
part 'pages/premium/purchase_status_page.dart';
part 'pages/premium/external_checkout_return_page.dart';
part 'pages/profile/friend_requests_page.dart';
part 'pages/profile/edit_profile_page.dart';
part 'pages/profile/manage_photos_page.dart';
part 'pages/profile/preferences_page.dart';
part 'pages/profile/photo_viewer_page.dart';
part 'pages/profile/profile_setup_page.dart';
part 'pages/profile/profile_page.dart';
part 'pages/profile/public_profile_page.dart';
part 'pages/matching/compatibility_details_page.dart';
part 'pages/safety/block_user_page.dart';
part 'pages/safety/report_user_page.dart';
part 'pages/secret_garden/secret_garden_page.dart';
part 'pages/secret_garden/access_requests_page.dart';
part 'pages/secret_garden/garden_management_page.dart';
part 'pages/secret_garden/garden_viewer_page.dart';
part 'pages/settings/settings_page.dart';
part 'pages/settings/blocked_users_page.dart';
part 'pages/settings/help_center_page.dart';
part 'pages/settings/language_page.dart';
part 'pages/settings/legal_page.dart';
part 'pages/settings/notification_settings_page.dart';
part 'pages/settings/privacy_page.dart';
part 'pages/settings/photo_display_settings_page.dart';
part 'pages/settings/security_page.dart';
part 'pages/settings/change_email_page.dart';
part 'pages/notifications/notifications_page.dart';
part 'pages/admin/admin_dashboard_page.dart';
part 'pages/admin/moderation_reports_page.dart';
part 'pages/admin/admin_users_page.dart';
part 'pages/admin/admin_test_chats_page.dart';
part 'pages/admin/admin_audit_page.dart';
part 'pages/admin/admin_operations_page.dart';
part 'shared/widgets/app_widgets.dart';
part 'shared/widgets/body_type_selector.dart';

/// Keeps every plain screen label on the same bilingual translation path.
/// User-generated values that are not present in the catalogue stay unchanged.
class Text extends StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : textSpan = null;

  const Text.rich(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : data = null;

  final String? data;
  final InlineSpan? textSpan;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final material.TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final String? semanticsIdentifier;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    final translatedSemantics = semanticsLabel == null
        ? null
        : context.tr(semanticsLabel!);
    if (textSpan != null) {
      return material.Text.rich(
        textSpan!,
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: translatedSemantics,
        semanticsIdentifier: semanticsIdentifier,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      );
    }
    return material.Text(
      context.tr(data!),
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: translatedSemantics,
      semanticsIdentifier: semanticsIdentifier,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }
}

class MapLoveApp extends StatefulWidget {
  const MapLoveApp({super.key});

  @override
  State<MapLoveApp> createState() => _MapLoveAppState();
}

class _MapLovNavigatorObserver extends NavigatorObserver {
  _MapLovNavigatorObserver(this.onRouteChanged);

  final void Function(Route<dynamic>?) onRouteChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    onRouteChanged(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    onRouteChanged(newRoute);
  }
}

Future<String> _authenticatedLandingRoute() async {
  await AuthService.instance.validateCurrentAccount();
  if (await AuthService.instance.requiresSocialRegistrationGate()) {
    return AppRoutes.socialAgeGate;
  }
  final complete = await AuthService.instance.isCurrentProfileComplete();
  return !complete
      ? AppRoutes.profileSetup
      : AuthService.instance.requiresPreferencesCompletion
      ? AppRoutes.preferences
      : AuthService.instance.requiresPhoneVerification
      ? AppRoutes.verifyPhone
      : AppRoutes.home;
}

class _MapLoveAppState extends State<MapLoveApp> with WidgetsBindingObserver {
  // Keeping a NavigatorObserver avoids reparenting a GlobalKey-owned
  // Navigator when the MaterialApp rebuilds after a locale change. Flutter
  // otherwise can leave inherited-widget dependents attached during route
  // replacement (the `_dependents.isEmpty` assertion).
  late final _navigatorObserver = _MapLovNavigatorObserver(_afterRouteChange);
  StreamSubscription<MapLovAuthEvent>? _authSubscription;
  Timer? _presenceHeartbeat;
  bool _authNavigationInProgress = false;
  bool _emailReminderShownForSession = false;
  StreamSubscription<List<MapLovNotification>>? _priorityNotifications;
  bool _priorityPopupBusy = false;
  bool _priorityRouteReady = false;
  bool _priorityForeground = true;

  void _afterRouteChange(Route<dynamic>? route) {
    if (route is PageRoute && route.settings.name != null) {
      _priorityRouteReady = const {
        AppRoutes.home,
        AppRoutes.messages,
        AppRoutes.chat,
        AppRoutes.discover,
        AppRoutes.profile,
        AppRoutes.notifications,
        AppRoutes.matches,
      }.contains(route.settings.name);
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_showPriorityContact()),
    );
    if (route == null ||
        route.settings.name == AppRoutes.splash ||
        _emailReminderShownForSession ||
        !AuthService.instance.needsEmailVerificationReminder) {
      return;
    }
    _emailReminderShownForSession = true;
    if (AuthService.instance.consumeEmailReminderSkip()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigatorObserver.navigator;
      if (mounted && navigator != null && navigator.mounted) {
        unawaited(_showPendingEmailReminder(navigator.context));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(PurchaseService.instance.initialize());
    _authSubscription = AuthService.instance.events.listen((event) {
      if (event == MapLovAuthEvent.signedIn) {
        _startPresence();
      } else if (event == MapLovAuthEvent.signedOut) {
        _presenceHeartbeat?.cancel();
        _priorityNotifications?.cancel();
        _priorityNotifications = null;
        _priorityRouteReady = false;
        UsageAnalyticsService.instance.stop();
        _emailReminderShownForSession = false;
      }
      if (event == MapLovAuthEvent.signedIn ||
          event == MapLovAuthEvent.passwordRecovery) {
        unawaited(_routeAfterAuth(event));
      }
    });
    // On Flutter web, Supabase can exchange and remove the callback code
    // before widgets subscribe. The persisted intent safely restores the
    // missing navigation decision without storing any token.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (kIsWeb &&
          AuthLinkConfig.isCallback(Uri.base) &&
          AuthService.instance.pendingAuthIntent != null &&
          AuthService.instance.hasActiveSession) {
        unawaited(_routeAfterAuth(MapLovAuthEvent.other));
      }
    });
    if (AuthService.instance.hasActiveSession) _startPresence();
  }

  Future<void> _routeAfterAuth(MapLovAuthEvent event) async {
    final navigator = _navigatorObserver.navigator;
    if (navigator == null || _authNavigationInProgress) return;
    _authNavigationInProgress = true;
    try {
      final intent = AuthService.instance.pendingAuthIntent;
      if (event == MapLovAuthEvent.passwordRecovery ||
          intent == MapLovAuthIntent.passwordRecovery) {
        navigator.pushNamedAndRemoveUntil(
          AppRoutes.resetPassword,
          (_) => false,
        );
        return;
      }
      if (!AuthService.instance.hasActiveSession) return;
      if (intent == MapLovAuthIntent.emailChange) {
        await AuthService.instance.clearPendingAuthIntent();
        navigator.pushNamedAndRemoveUntil(AppRoutes.security, (_) => false);
        return;
      }
      final destination = await _authenticatedLandingRoute();
      if (intent != null) await AuthService.instance.clearPendingAuthIntent();
      navigator.pushNamedAndRemoveUntil(destination, (_) => false);
    } catch (_) {
      // Account validation owns the user-facing error on the login screen.
      navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    } finally {
      _authNavigationInProgress = false;
    }
  }

  void _startPresence() {
    unawaited(PurchaseService.instance.retryPending());
    _presenceHeartbeat?.cancel();
    UsageAnalyticsService.instance.start();
    unawaited(MapLovRepository.instance.setPresence(true));
    _priorityNotifications ??= MapLovRepository.instance
        .watchNotifications()
        .listen(
          (_) => unawaited(_showPriorityContact()),
          onError: (Object _) {},
        );
    unawaited(_showPriorityContact());
    _presenceHeartbeat = Timer.periodic(const Duration(minutes: 1), (_) {
      UsageAnalyticsService.instance.heartbeat();
      unawaited(MapLovRepository.instance.setPresence(true));
      unawaited(_showPriorityContact());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _priorityForeground = state == AppLifecycleState.resumed;
    if (!AuthService.instance.hasActiveSession) return;
    if (state == AppLifecycleState.resumed) {
      _startPresence();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _presenceHeartbeat?.cancel();
      UsageAnalyticsService.instance.stop();
      unawaited(MapLovRepository.instance.setPresence(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceHeartbeat?.cancel();
    UsageAnalyticsService.instance.stop();
    unawaited(MapLovRepository.instance.setPresence(false));
    _authSubscription?.cancel();
    _priorityNotifications?.cancel();
    super.dispose();
  }

  Future<void> _showPriorityContact() async {
    if (!mounted ||
        _priorityPopupBusy ||
        !_priorityRouteReady ||
        !_priorityForeground ||
        !AuthService.instance.hasActiveSession) {
      return;
    }
    final navigator = _navigatorObserver.navigator;
    final popupContext = navigator?.overlay?.context;
    if (navigator == null || popupContext == null) return;
    final userId = MapLovRepository.instance.currentUserId;
    _priorityPopupBusy = true;
    try {
      final contact = await MapLovRepository.instance.claimPlatinumPopup();
      if (contact == null ||
          !mounted ||
          !popupContext.mounted ||
          userId != MapLovRepository.instance.currentUserId) {
        return;
      }
      final action = await showDialog<String>(
        context: popupContext,
        barrierDismissible: false,
        builder: (_) => const PlatinumFirstContactDialog(),
      );
      if (!mounted || userId != MapLovRepository.instance.currentUserId) return;
      if (action == 'ignore') {
        await MapLovRepository.instance.ignorePlatinumContact(contact.id);
      } else if (action == 'open') {
        final profile = await MapLovRepository.instance.conversationPartner(
          contact.senderId,
        );
        if (profile != null &&
            mounted &&
            navigator.mounted &&
            userId == MapLovRepository.instance.currentUserId) {
          await navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => ChatScreen(
                conversationId: contact.conversationId,
                profile: profile,
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted &&
          popupContext.mounted &&
          userId == MapLovRepository.instance.currentUserId) {
        ScaffoldMessenger.maybeOf(popupContext)?.showSnackBar(
          SnackBar(
            content: Text(
              popupContext.tr(
                'Unable to update this contact. Please try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      _priorityPopupBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: LocaleService.instance,
      builder: (context, _) => MaterialApp(
        navigatorObservers: [_navigatorObserver],
        debugShowCheckedModeBanner: false,
        title: 'MapLov',
        locale: LocaleService.instance.locale,
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          MapLovLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.coral,
            primary: AppColors.coral,
            surface: AppColors.white,
          ),
          scaffoldBackgroundColor: AppColors.white,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: AppColors.lightGray,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
        ),
        // Web must honor /auth/callback from the browser. Native launches
        // continue through the splash screen while Supabase handles the URI.
        initialRoute: kIsWeb ? null : AppRoutes.splash,
        onGenerateInitialRoutes: AppRouter.onGenerateInitialRoutes,
        routes: AppRouter.routes,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}

bool _hasDisplayableProfileImage(UserProfile profile) =>
    profile.imagePath.trim().isNotEmpty &&
    profile.imagePath != 'assets/profile/profile_user_placeholder.png';

ImageProvider<Object> profileImageProvider(UserProfile profile) =>
    profile.hasNetworkImage
    ? NetworkImage(profile.imagePath)
    : _hasDisplayableProfileImage(profile)
    ? AssetImage(profile.imagePath)
    : const AssetImage('assets/logos/splash_logo.png');

Widget _emptyProfilePhoto({double? width, double? height}) => ColoredBox(
  color: AppColors.palePink,
  child: SizedBox(
    width: width,
    height: height,
    child: const Center(
      child: Icon(Icons.person_outline, color: AppColors.softPink, size: 64),
    ),
  ),
);

Widget profileImage(
  UserProfile profile, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
}) => profile.hasNetworkImage
    ? Image.network(
        profile.imagePath,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, _, _) =>
            _emptyProfilePhoto(width: width, height: height),
      )
    : _hasDisplayableProfileImage(profile)
    ? Image.asset(profile.imagePath, fit: fit, width: width, height: height)
    : _emptyProfilePhoto(width: width, height: height);

Widget mediaImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  Alignment alignment = Alignment.center,
  double? width,
  double? height,
}) => path.startsWith('http')
    ? Image.network(
        path,
        fit: fit,
        alignment: alignment,
        width: width,
        height: height,
      )
    : Image.asset(
        path,
        fit: fit,
        alignment: alignment,
        width: width,
        height: height,
      );

Future<XFile?> pickImageForUpload(
  BuildContext context, {
  int imageQuality = 88,
  double? maxWidth = 2048,
}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  return ImagePicker().pickImage(
    source: source,
    imageQuality: imageQuality,
    maxWidth: maxWidth,
    maxHeight: maxWidth,
  );
}

Future<List<XFile>> pickImagesForUpload(
  BuildContext context, {
  int imageQuality = 88,
  double? maxWidth = 2048,
}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            key: const Key('choose_multiple_photos'),
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose multiple photos'),
            subtitle: const Text('Select all the photos to upload at once'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return const [];
  final picker = ImagePicker();
  if (source == ImageSource.gallery) {
    return picker.pickMultiImage(
      imageQuality: imageQuality,
      maxWidth: maxWidth,
      maxHeight: maxWidth,
    );
  }
  final image = await picker.pickImage(
    source: source,
    imageQuality: imageQuality,
    maxWidth: maxWidth,
    maxHeight: maxWidth,
  );
  return image == null ? const [] : [image];
}

Future<bool> confirmFaceVerificationConsent(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Private selfie verification'),
        actions: [
          TextButton(
            onPressed: () async {
              await Navigator.push(
                dialogContext,
                MaterialPageRoute(
                  builder: (_) => const _LegalDocumentScreen(
                    document: _faceVerificationDocument,
                  ),
                ),
              );
            },
            child: const Text('Read the detailed notice'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('accept_face_verification'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('I understand and agree'),
          ),
        ],
      ),
    ) ??
    false;
