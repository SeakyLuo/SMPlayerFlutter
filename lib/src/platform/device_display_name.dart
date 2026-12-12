import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

Future<String> localDeviceDisplayName() async {
  if (Platform.isIOS) return (await DeviceInfoPlugin().iosInfo).model;
  final hostname = Platform.localHostname;
  if (Platform.isAndroid && hostname == 'localhost') {
    return (await DeviceInfoPlugin().androidInfo).model;
  }
  return hostname;
}
