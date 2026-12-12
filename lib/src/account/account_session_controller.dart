import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../i18n/app_i18n.dart';
import '../platform/device_display_name.dart';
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
    _service = AccountServiceClient(
      client,
      language:
          () async => (await ref.read(smPlayerI18nProvider.future)).locale,
    );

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
      deviceName: await localDeviceDisplayName(),
    );
    final account = (email: email, session: session);
    await _save(account);
    state = AsyncData(account);
  }

  Future<void> signInWithPassword(String email, String password) async {
    final session = await _service.loginWithPassword(
      email: email,
      password: password,
      deviceName: await localDeviceDisplayName(),
    );
    final account = (email: email, session: session);
    await _save(account);
    state = AsyncData(account);
  }

  Future<void> setPassword(String password) async {
    final account = state.requireValue!;
    final session = await _withAccount(
      (accessToken) => _service.updatePassword(password, accessToken),
    );
    final updated = (email: account.email, session: session);
    await _save(updated);
    state = AsyncData(updated);
  }

  Future<String> remoteAccessToken() async {
    final account = state.requireValue!;
    final jwt = account.session.accessToken.split('.');
    final claims =
        jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(jwt[1]))))
            as Map<String, dynamic>;
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      (claims['exp'] as int) * 1000,
    );
    if (expiry.isAfter(DateTime.now().add(const Duration(seconds: 30)))) {
      return account.session.accessToken;
    }
    return _renewAccessToken(account);
  }

  Future<List<AccountRemoteHost>> listRemoteHosts() =>
      _withAccount(_service.listRemoteHosts);

  Future<String> createRemoteInvite(String deviceId) =>
      _withAccount((token) => _service.createRemoteInvite(token, deviceId));

  Future<void> redeemRemoteInvite(String deviceId, String code) => _withAccount(
    (token) => _service.redeemRemoteInvite(token, deviceId, code),
  );

  Future<void> setRemoteHost({
    required String deviceId,
    required String deviceName,
    required bool enabled,
  }) => _withAccount(
    (accessToken) => _service.setRemoteHost(
      accessToken: accessToken,
      deviceId: deviceId,
      deviceName: deviceName,
      enabled: enabled,
    ),
  );

  Future<T> _withAccount<T>(
    Future<T> Function(String accessToken) request,
  ) async {
    final account = state.requireValue!;
    try {
      return await request(account.session.accessToken);
    } on AccountServiceException catch (error) {
      if (error.code != 401004) rethrow;
      final token = await _renewAccessToken(account);
      return request(token);
    }
  }

  (SignedInAccount, Future<String>)? _renewingAccessToken;

  Future<String> _renewAccessToken(SignedInAccount account) async {
    final current = state.valueOrNull;
    if (current == null || current.email != account.email) {
      throw const AccountServiceException(401, null);
    }
    if (current.session != account.session) return current.session.accessToken;

    final pending = _renewingAccessToken;
    if (pending != null && pending.$1 == account) return pending.$2;
    final renewal = _refreshSession(account);
    _renewingAccessToken = (account, renewal);
    try {
      return await renewal;
    } finally {
      if (identical(_renewingAccessToken?.$2, renewal)) {
        _renewingAccessToken = null;
      }
    }
  }

  Future<String> _refreshSession(SignedInAccount account) async {
    final session = await _service.refresh(account.session.refreshToken);
    if (state.valueOrNull != account) {
      throw const AccountServiceException(401, null);
    }
    final updated = (email: account.email, session: session);
    await _save(updated);
    if (state.valueOrNull != account) {
      throw const AccountServiceException(401, null);
    }
    state = AsyncData(updated);
    return session.accessToken;
  }

  Future<void> signOut() async {
    final previous = state;
    final renewal = _renewingAccessToken?.$2;
    state = const AsyncLoading();
    try {
      if (renewal != null) {
        // A renewal that has already started writing must finish before deletion.
        try {
          await renewal;
        } catch (_) {
          // A stale or failed renewal does not prevent local sign-out.
        }
      }
      await _storage.delete(key: _storageKey);
      state = const AsyncData(null);
    } catch (_) {
      state = previous;
      rethrow;
    }
  }

  Future<void> _save(SignedInAccount account) => _storage.write(
    key: _storageKey,
    value: jsonEncode({
      'email': account.email,
      'refreshToken': account.session.refreshToken,
    }),
  );
}
