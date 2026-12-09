import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/dashboard/provider/privacy_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PrivacyModeNotifier', () {
    test('inicia desativado, alterna e persiste no SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = PrivacyModeNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifier.state, isFalse);

      await notifier.toggle();
      expect(notifier.state, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('kuanto_privacy_mode'), isTrue);

      await notifier.setPrivate(false);
      expect(notifier.state, isFalse);
      expect(prefs.getBool('kuanto_privacy_mode'), isFalse);
    });

    test('carrega estado persistido como true', () async {
      SharedPreferences.setMockInitialValues({'kuanto_privacy_mode': true});
      final notifier = PrivacyModeNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifier.state, isTrue);
    });
  });
}
