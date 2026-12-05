import 'package:flutter/foundation.dart';

class AccountServiceEnvironment {
  const AccountServiceEnvironment._();

  static const _environment = String.fromEnvironment(
    'SMPLAYER_ACCOUNT_ENV',
    defaultValue: kReleaseMode ? 'production' : 'test',
  );

  static Uri get baseUri => switch (_environment) {
    'test' => Uri.https('test.api.sjreet.com'),
    'staging' => Uri.https('st.api.sjreet.com'),
    'production' => Uri.https('api.sjreet.com'),
    _ => throw StateError('Unsupported SMPLAYER_ACCOUNT_ENV: $_environment'),
  };
}
