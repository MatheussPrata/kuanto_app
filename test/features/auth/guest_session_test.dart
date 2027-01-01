import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/auth/models/auth_models.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/auth/repository/auth_repository.dart';

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({required this.guest});

  final bool guest;
  bool loggedOut = false;

  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<bool> isGuestMode() async => guest;

  @override
  Future<void> logout() async {
    loggedOut = true;
  }

  @override
  Future<bool> refreshToken() async => true;

  @override
  Future<User?> getStoredUser() async => User(
        id: guest ? 'guest_1' : 'user-1',
        email: guest ? 'guest@local' : 'matheus@example.com',
        username: guest ? 'Convidado_5157' : 'Matheus',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sessão de convidado antiga é descartada e cai no login', () async {
    final repository = _FakeAuthRepository(guest: true);
    final controller = AuthController(repository);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(repository.loggedOut, isTrue);
    expect(controller.state.status, AuthStatus.unauthenticated);
    expect(controller.state.user, isNull);
    controller.dispose();
  });

  test('sessão real existente é preservada ao abrir', () async {
    final repository = _FakeAuthRepository(guest: false);
    final controller = AuthController(repository);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(repository.loggedOut, isFalse);
    expect(controller.state.status, AuthStatus.authenticated);
    expect(controller.state.user?.username, 'Matheus');
    controller.dispose();
  });
}
