/// Explicit backend selection for license-tester builds; the server decides access.
abstract final class BillingTestConfig {
  static const enabled = bool.fromEnvironment(
    'BILLING_TEST_MODE',
    defaultValue: false,
  );
  static const projectRef = String.fromEnvironment('BILLING_TEST_PROJECT_REF');

  static void validate({
    required bool testMode,
    required String url,
    required String key,
    required String testProjectRef,
  }) {
    if (!testMode) return;
    final uri = Uri.tryParse(url);
    final local =
        testProjectRef == 'local' &&
        const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri?.host) &&
        uri?.port == 54321 &&
        const {'http', 'https'}.contains(uri?.scheme);
    final selectedProject =
        RegExp(r'^[a-z]{20}$').hasMatch(testProjectRef) &&
        uri?.scheme == 'https' &&
        uri?.host == '$testProjectRef.supabase.co';
    if ((!local && !selectedProject) ||
        key.trim().isEmpty ||
        uri?.userInfo.isNotEmpty == true ||
        uri?.hasQuery == true ||
        uri?.hasFragment == true) {
      throw StateError(
        'Billing test builds require a matching Supabase URL and an explicit publishable key. Test access is controlled by the server.',
      );
    }
  }
}
