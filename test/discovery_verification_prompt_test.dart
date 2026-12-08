import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/app.dart' as app;

void main() {
  for (final language in ['fr', 'en']) {
    for (final skip in [true, false]) {
      testWidgets(
        '$language unverified prompt ${skip ? 'continues' : 'requests verification'}',
        (tester) async {
          bool? result;
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(language),
              supportedLocales: const [Locale('fr'), Locale('en')],
              localizationsDelegates: const [
                app.MapLovLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async =>
                        result = await app.confirmUnverifiedDiscoveryVisibility(
                          context,
                          isVerified: false,
                        ),
                    child: const Text('Continue'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              language == 'fr'
                  ? 'Améliorez votre visibilité !'
                  : 'Improve your visibility!',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              language == 'fr'
                  ? 'À conditions équivalentes, les profils vérifiés apparaissent avant les profils non vérifiés dans les résultats de recherche.'
                  : 'All other conditions being equal, verified profiles appear before unverified profiles in search results.',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              language == 'fr' ? 'Vérifier mon profil' : 'Verify my profile',
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              language == 'fr' ? 'Ignorer pour le moment' : 'Skip for now',
            ),
            findsOneWidget,
          );
          expect(result, isNull);
          await tester.tap(
            find.byKey(
              Key(
                skip
                    ? 'unverified_visibility_skip'
                    : 'unverified_visibility_verify',
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(result, skip);
          expect(
            find.byKey(const Key('unverified_discovery_visibility_dialog')),
            findsNothing,
          );
        },
      );
    }
    testWidgets(
      '$language already verified profiles never receive the prompt',
      (tester) async {
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('fr'), Locale('en')],
            localizationsDelegates: const [
              app.MapLovLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async =>
                      result = await app.confirmUnverifiedDiscoveryVisibility(
                        context,
                        isVerified: true,
                      ),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(result, true);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }
}
