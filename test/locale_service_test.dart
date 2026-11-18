import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/services/locale_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'loading or selecting the current language does not rebuild the app',
    () async {
      SharedPreferences.setMockInitialValues({'maplov_locale': 'fr'});
      final locale = LocaleService.instance;
      var notifications = 0;
      void onChanged() => notifications++;
      locale.addListener(onChanged);
      addTearDown(() => locale.removeListener(onChanged));

      await locale.load(deviceLocale: const Locale('en'));
      expect(locale.locale, const Locale('fr'));
      expect(notifications, 1);

      await locale.load(deviceLocale: const Locale('en'));
      await locale.setLanguage('fr');
      expect(notifications, 1);

      await locale.setLanguage('en');
      expect(notifications, 2);
    },
  );
}
