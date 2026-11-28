import 'package:flutter_test/flutter_test.dart';
import 'package:maplove/config/billing_test_config.dart';

void main() {
  test(
    'test builds accept the existing project; authorization remains server-side',
    () {
      BillingTestConfig.validate(
        testMode: true,
        url: 'https://heqkgexzlhdnmrkuikle.supabase.co',
        key: 'mock-public',
        testProjectRef: 'heqkgexzlhdnmrkuikle',
      );
    },
  );
  test(
    'test builds require an explicit public key and matching isolated project',
    () {
      for (final key in ['', 'mock-public']) {
        expect(
          () => BillingTestConfig.validate(
            testMode: true,
            url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
            key: key,
            testProjectRef: 'bbbbbbbbbbbbbbbbbbbb',
          ),
          throwsStateError,
        );
      }
      expect(
        () => BillingTestConfig.validate(
          testMode: true,
          url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
          key: '',
          testProjectRef: 'aaaaaaaaaaaaaaaaaaaa',
        ),
        throwsStateError,
      );
    },
  );
  test('isolated hosted and Android emulator environments are accepted', () {
    BillingTestConfig.validate(
      testMode: true,
      url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
      key: 'mock-public',
      testProjectRef: 'aaaaaaaaaaaaaaaaaaaa',
    );
    BillingTestConfig.validate(
      testMode: true,
      url: 'http://10.0.2.2:54321',
      key: 'mock-public',
      testProjectRef: 'local',
    );
    expect(
      () => BillingTestConfig.validate(
        testMode: true,
        url: 'http://example.com:54321',
        key: 'mock-public',
        testProjectRef: 'local',
      ),
      throwsStateError,
    );
  });
  test('commercial defaults and backend configuration remain unchanged', () {
    expect(BillingTestConfig.enabled, false);
    BillingTestConfig.validate(
      testMode: false,
      url: 'https://heqkgexzlhdnmrkuikle.supabase.co',
      key: '',
      testProjectRef: '',
    );
  });
}
