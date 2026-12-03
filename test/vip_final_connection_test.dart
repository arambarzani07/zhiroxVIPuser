import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zhirox/services/pb_service.dart';
import 'package:zhirox/utils/constants.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rejects a preinitialized different project', () async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://different-project.invalid',
      publishableKey: 'synthetic-fixture-only',
      authOptions: const FlutterAuthClientOptions(persistSession: false),
    );
    try {
      await expectLater(PBService.ensureInitialized(), throwsStateError);
      expect(() => PBService.client, throwsStateError);
    } finally {
      await Supabase.instance.dispose();
    }
  });

  test('USER initializes only the exact FINAL project, once', () async {
    SharedPreferences.setMockInitialValues({});
    expect(SupabaseConfig.url, 'https://ryzgbajgjctmliwhvezo.supabase.co');
    expect(() => PBService.client, throwsStateError);
    final first = PBService.ensureInitialized();
    final second = PBService.ensureInitialized();
    expect(identical(first, second), isTrue);
    await Future.wait([first, second]);
    expect(
      PBService.client.rest.url,
      'https://ryzgbajgjctmliwhvezo.supabase.co/rest/v1',
    );
    await Supabase.instance.dispose();
  });
}
