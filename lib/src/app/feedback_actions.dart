import 'package:url_launcher/url_launcher.dart';

import '../i18n/app_i18n.dart';
import '../platform/desktop_feature_service.dart';
import '../platform/system_log.dart';

const _feedbackIssueUrl = 'https://github.com/SeakyLuo/SMPlayerFlutter/issues';
const _feedbackEmailAddress = 'luokiss9@qq.com';

Future<void> sendFeedbackEmail(SmPlayerI18n i18n) async {
  final subject = i18n.t('settings.feedbackEmailSubject', {
    'appName': i18n.t('app.shell'),
  });
  await launchUrl(
    Uri(
      scheme: 'mailto',
      path: _feedbackEmailAddress,
      queryParameters: {'subject': subject},
    ),
  );
}

Future<void> openFeedbackInBrowser() async {
  await launchUrl(Uri.parse(_feedbackIssueUrl));
}

Future<void> openPrivacyPolicy() async {
  await launchUrl(
    Uri.parse('https://github.com/SeakyLuo/SMPlayerFlutter/blob/main/privacy.md'),
    mode: LaunchMode.externalApplication,
  );
}

Future<void> revealSystemLogs() async {
  await SystemLog.flush();
  final logsDirectory = await SystemLog.directory;
  await logsDirectory.create(recursive: true);
  await openFolderInShell(logsDirectory.path);
}
