import 'dart:convert';

import 'package:basic_utils/basic_utils.dart';
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart';

import 'account_service_environment.dart';

typedef AccountSession = ({String accessToken, String refreshToken});

class AccountServiceClient {
  AccountServiceClient(this._client);

  final http.Client _client;

  Future<void> sendEmailCode(String email) async {
    await _post('/service/account/email/verificationCode/send', {
      'email': email,
    });
  }

  Future<AccountSession> loginWithEmail({
    required String email,
    required String verificationCode,
    required bool passwordRecovery,
    required String deviceName,
  }) async {
    final data = await _post('/service/account/email/login', {
      'email': email,
      'verificationCode': verificationCode,
      'passwordRecovery': passwordRecovery,
      'deviceName': deviceName,
    });
    return _session(data);
  }

  Future<AccountSession> loginWithPassword({
    required String email,
    required String password,
    required String deviceName,
  }) async {
    final credentials = await _encryptedPassword(password);
    final data = await _post('/service/account/email/password/login', {
      'email': email,
      'deviceName': deviceName,
      ...credentials,
    });
    return _session(data);
  }

  Future<AccountSession> updatePassword(
    String password,
    String accessToken,
  ) async {
    final credentials = await _encryptedPassword(password);
    final data = await _post(
      '/service/user/current/password/update',
      credentials,
      accessToken: accessToken,
    );
    return _session(data);
  }

  Future<Map<String, String>> _encryptedPassword(String password) async {
    final publicKey =
        await _post('/service/account/publicKey/get', {}) as String;
    final pem =
        '-----BEGIN PUBLIC KEY-----\n$publicKey\n-----END PUBLIC KEY-----';
    final key = CryptoUtils.rsaPublicKeyFromPem(pem);
    final cipher = PKCS1Encoding(RSAEngine())
      ..init(true, PublicKeyParameter<RSAPublicKey>(key));
    return {
      'publicKey': publicKey,
      'password': base64Encode(cipher.process(utf8.encode(password))),
    };
  }

  Future<AccountSession> refresh(String refreshToken) async {
    final data = await _post('/service/account/token/refresh', {
      'refreshToken': refreshToken,
    });
    return _session(data);
  }

  Future<Object?> _post(
    String path,
    Map<String, Object> body, {
    String? accessToken,
  }) async {
    final response = await _client
        .post(
          AccountServiceEnvironment.baseUri.resolve(path),
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            if (accessToken != null) 'Cookie': 'sjreet_at=$accessToken',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw AccountServiceException(response.statusCode, null);
    }
    final envelope =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final code = envelope['code'] as int;
    if (code != 200) {
      throw AccountServiceException(code, envelope['message'] as String?);
    }
    return envelope['data'];
  }

  AccountSession _session(Object? data) {
    final session = data as Map<String, dynamic>;
    return (
      accessToken: session['accessToken'] as String,
      refreshToken: session['refreshToken'] as String,
    );
  }
}

class AccountServiceException implements Exception {
  const AccountServiceException(this.code, this.message);

  final int code;
  final String? message;
}
