import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/app.dart'
    show PlatinumContactBanner, PlatinumFirstContactDialog;
import 'package:maplove/models/platinum_contact.dart';
import 'package:maplove/services/locale_service.dart';
import 'package:maplove/services/maplov_repository.dart';

PlatinumContact contact({
  String status = 'sent',
  bool sender = true,
  bool canIgnore = false,
}) => PlatinumContact.fromJson({
  'id': 'contact',
  'conversation_id': 'conversation',
  'message_id': 'message',
  'sender_id': 'daniel',
  'recipient_id': 'rosa',
  'status': status,
  'is_sender': sender,
  'can_ignore': canIgnore,
});

Widget host(Widget child, {String language = 'en'}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: const [Locale('en'), Locale('fr')],
  localizationsDelegates: const [
    MapLovLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

void main() {
  test('public projection distinguishes all first-contact results', () {
    expect(contact().label, 'Message sent');
    expect(contact(status: 'read').label, 'Message read');
    expect(contact(status: 'replied').label, 'Reply received');
    expect(contact(status: 'ignored').label, 'Contact ignored');
    expect(contact(status: 'unavailable').label, 'Contact now unavailable');
  });

  test(
    'Platinum is represented correctly without changing old tier labels',
    () {
      const info = SubscriptionInfo(
        tier: 'platinum',
        baseTier: 'platinum',
        provider: 'google',
      );
      expect(info.isPlatinum, isTrue);
      expect(info.isVip, isTrue);
      expect(info.isPremium, isTrue);
      expect(info.hasPaidSubscription, isTrue);
      expect(info.displayName, 'Platinum');
      expect(info.baseDisplayName, 'Platinum');
      expect(const SubscriptionInfo(tier: 'vip').displayName, 'VIP');
      expect(const SubscriptionInfo(tier: 'elite').displayName, 'VIP');
      expect(const SubscriptionInfo(tier: 'plus').displayName, 'Plus');
    },
  );

  testWidgets(
    'ignored result is displayed in French without a rejection action for sender',
    (tester) async {
      await tester.pumpWidget(
        host(
          PlatinumContactBanner(contact: contact(status: 'ignored')),
          language: 'fr',
        ),
      );
      expect(find.text('Premier contact Platinum'), findsOneWidget);
      expect(find.text('Contact ignoré'), findsOneWidget);
      expect(
        find.text('Le destinataire a choisi de ne pas poursuivre cet échange.'),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'only a recipient with server permission can ignore from the banner',
    (tester) async {
      var ignored = false;
      await tester.pumpWidget(
        host(
          PlatinumContactBanner(
            contact: contact(sender: false, canIgnore: true),
            onIgnore: () => ignored = true,
          ),
        ),
      );
      await tester.tap(find.text('Ignore first contact'));
      expect(ignored, isTrue);
      await tester.pumpWidget(
        host(PlatinumContactBanner(contact: contact(status: 'unavailable'))),
      );
      expect(find.text('Contact now unavailable'), findsOneWidget);
      expect(find.text('Ignore first contact'), findsNothing);
    },
  );

  testWidgets('priority popup opens conversation directly without acceptance', (
    tester,
  ) async {
    String? action;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async => action = await showDialog<String>(
              context: context,
              builder: (_) => const PlatinumFirstContactDialog(),
            ),
            child: const Text('Show'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Platinum first contact'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    await tester.tap(find.text('Open conversation'));
    await tester.pumpAndSettle();
    expect(action, 'open');
  });

  test(
    'ignore notifications are recognized by server metadata, not their text',
    () {
      final notification = MapLovNotification(
        id: 'id',
        title: 'A localized title',
        body: '',
        kind: 'system',
        createdAt: DateTime(2026),
        isRead: false,
        data: const {'event': 'platinum_contact_ignored'},
      );
      expect(notification.isPlatinumIgnored, isTrue);
      final other = MapLovNotification(
        id: 'other',
        title: 'Your first contact was ignored.',
        body: '',
        kind: 'system',
        createdAt: DateTime(2026),
        isRead: false,
      );
      expect(other.isPlatinumIgnored, isFalse);
    },
  );
}
