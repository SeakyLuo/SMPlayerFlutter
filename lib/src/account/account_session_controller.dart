import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'account_service_client.dart';
import 'account_service_environment.dart';

typedef SignedInAccount = ({String email, AccountSession session});

final accountSessionProvider =
    AsyncNotifierProvider<AccountSessionController, SignedInAccount?>(
      AccountSessionController.new,
    );

class AccountSessionController extends AsyncNotifier<SignedInAccount?> {
  static const _storage = FlutterSecureStorage();
  static String get _storageKey =>
      'account-session:${AccountServiceEnvironment.baseUri.host}';

  late AccountServiceClient _service;

  @override
  Future<SignedInAccount?> build() async {
    final client = http.Client();
    ref.onDispose(client.close);
    _service = AccountServiceClient(client);

    final value = await _storage.read(key: _storageKey);
    if (value == null) return null;
    final saved = jsonDecode(value) as Map<String, dynamic>;
    try {
      final session = await _service.refresh(saved['refreshToken'] as String);
      final account = (email: saved['email'] as String, session: session);
      await _save(account);
      return account;
    } on AccountServiceException catch (error) {
      if (error.code != 401 && error.code != 401005 && error.code != 401008) {
        rethrow;
      }
      await _storage.delete(key: _storageKey);
      return null;
    }
  }

  Future<void> sendCode(String email) => _service.sendEmailCode(email);

  Future<void> signIn(
    String email,
    String code, {
    required bool passwordRecovery,
  }) async {
    final session = await _service.loginWithEmail(
      email: email,
      verificationCode: code,
      passwordRecovery: passwordRecovery,
      deviceName: Platform.localHostname,
    );
    final account = (email: email, session: session);
    await _save(account);
    state = AsyncData(account);
  }

  Future<void> signInWithPassword(String email, String password) async {
    final session = await _service.loginWithPassword(
      email: email,
      password: password,
      deviceName: Platform.localHostname,
    );
    final account = (email: email, session: session);
    await _save(account);
    state = AsyncData(account);
  }

  Future<void> setPassword(String password) async {
    final account = state.requireValue!;
    final session = await _service.updatePassword(
      password,
      account.session.accessToken,
    );
    final updated = (email: account.email, session: session);
    await _save(updated);
    state = AsyncData(updated);
  }

  Future<void> signOut() async {
    await _storage.delete(key: _storageKey);
    state = const AsyncData(null);
  }

  Future<void> _save(SignedInAccount account) => _storage.write(
    key: _storageKey,
    value: jsonEncode({
      'email': account.email,
      'refreshToken': account.session.refreshToken,
    }),
  );
}
