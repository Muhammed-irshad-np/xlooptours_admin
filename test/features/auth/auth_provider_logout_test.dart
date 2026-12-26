import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/core/error/failures.dart';
import 'package:xloop_invoice/features/auth/domain/entities/user_entity.dart';
import 'package:xloop_invoice/features/auth/domain/repositories/auth_repository.dart';
import 'package:xloop_invoice/features/auth/domain/usecases/auth_getters.dart';
import 'package:xloop_invoice/features/auth/domain/usecases/sign_in_with_email.dart';
import 'package:xloop_invoice/features/auth/domain/usecases/sign_out.dart';
import 'package:xloop_invoice/features/auth/presentation/providers/auth_provider.dart';

const _user = UserEntity(id: 'u1', email: 'user@example.com');

class _Repository implements AuthRepository {
  final states = StreamController<UserEntity?>.broadcast(sync: true);

  @override
  Stream<UserEntity?> get authStateChanges => states.stream;

  @override
  Future<Either<Failure, UserEntity>> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => const Right(_user);

  @override
  Future<Either<Failure, void>> signOut() async {
    states.add(null);
    return const Right(null);
  }

  @override
  Future<void> touchLastActive() async {}

  @override
  bool get isSessionExpired => false;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  test('hasLoggedOut holds from Logout until the next sign-in', () async {
    final repository = _Repository();
    final auth = AuthProvider(
      signInWithEmail: SignInWithEmail(repository),
      signOut: SignOut(repository),
      getCurrentUser: GetCurrentUser(repository),
      getAuthStateChanges: GetAuthStateChanges(repository),
      authRepository: repository,
    );
    addTearDown(auth.dispose);
    repository.states.add(_user);
    expect(auth.hasLoggedOut, isFalse);

    // The router reads both values on every change, so the flag has to be up
    // by the time the user is gone.
    final whenSignedOut = <bool>[];
    auth.addListener(() {
      if (auth.user == null) whenSignedOut.add(auth.hasLoggedOut);
    });
    await auth.logout();
    expect(whenSignedOut, isNotEmpty);
    expect(whenSignedOut, everyElement(isTrue));

    await auth.login('user@example.com', 'secret');
    expect(auth.hasLoggedOut, isFalse);
  });
}
