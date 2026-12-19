import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/app/smplayer_auto_hide_scrollbar.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/ui/popup_dialog.dart';
import 'package:smplayer_flutter/src/settings/release_notes_model.dart';
import 'package:smplayer_flutter/src/settings/settings_page.dart'
    show showSmPlayerAccountDialog;

class ReleaseNotesDialog extends StatefulWidget {
  const ReleaseNotesDialog({
    super.key,
    required this.version,
    required this.onClose,
  });

  final String? version;
  final VoidCallback onClose;

  @override
  State<ReleaseNotesDialog> createState() => _ReleaseNotesDialogState();
}

class _ReleaseNotesDialogState extends State<ReleaseNotesDialog> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final releaseNotes = getReleaseNotes(i18n);

    return PopupDialog(
      overlayClassName: 'music-dialog-overlay ReleaseNotesDialogOverlay',
      className: 'release-notes-dialog ContentDialog ReleaseNotesDialog',
      navClassName: 'music-dialog-pivot ReleaseNotesDialogPivot',
      navLabel: i18n.t('settings.releaseNotes'),
      ariaLabel: i18n.t('settings.releaseNotes'),
      width: 640,
      height: 600,
      onClose: widget.onClose,
      navChildren: [
        Expanded(child: PopupDialogTitle(i18n.t('settings.releaseNotes'))),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 44),
        child: SmPlayerAutoHideScrollbar(
          controller: _scrollController,
          trailingGutter: 14,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: ListView.separated(
              controller: _scrollController,
              primary: false,
              padding: const EdgeInsets.only(right: 14),
              itemCount: releaseNotes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 18),
              itemBuilder: (context, index) {
                return _ReleaseNoteVersion(entry: releaseNotes[index]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ReleaseNoteVersion extends StatelessWidget {
  const _ReleaseNoteVersion({required this.entry});

  final ReleaseNoteEntry entry;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    final title =
        entry.version == 'History Updates'
            ? i18n.t('settings.releaseNotesIntro')
            : '${i18n.t('settings.releaseNotesVersion')} ${entry.version}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            color: colors.textStrong,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        ...entry.items.map((item) => _ReleaseNoteItem(text: item)),
      ],
    );
  }
}

class _ReleaseNoteItem extends StatelessWidget {
  const _ReleaseNoteItem({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = PopupDialogColors.resolve(context);
    final parts = text.split('{signIn}');
    final style = TextStyle(color: colors.textStrong, height: 1.35);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              width: 5,
              height: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: parts.first),
                  if (parts.length > 1) ...[
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: colors.accent,
                          textStyle: DefaultTextStyle.of(
                            context,
                          ).style.copyWith(
                            height: 1.35,
                            decoration: TextDecoration.underline,
                            decorationColor: colors.accent,
                          ),
                        ),
                        onPressed: () => showSmPlayerAccountDialog(context),
                        child: Text(context.smPlayerI18n.t('account.signIn')),
                      ),
                    ),
                    TextSpan(text: parts.last),
                  ],
                ],
              ),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}
