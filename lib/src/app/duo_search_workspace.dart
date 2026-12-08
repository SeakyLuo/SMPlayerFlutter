import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/app_i18n.dart';
import '../library/data/library_models.dart';
import '../library/data/library_providers.dart';
import '../library/ui/page_search_history_panel.dart';
import '../library/ui/search_page.dart';
import 'shell_colors.dart';
import 'smplayer_glass.dart';

class DuoSearchWorkspace extends ConsumerStatefulWidget {
  const DuoSearchWorkspace({super.key, required this.trailingInset});

  final double trailingInset;

  @override
  ConsumerState<DuoSearchWorkspace> createState() => _DuoSearchWorkspaceState();
}

class _DuoSearchWorkspaceState extends ConsumerState<DuoSearchWorkspace> {
  var _draft = '';
  var _query = '';
  var _focused = false;
  var _editingHistory = false;

  void _submit() {
    final query = _draft.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _query = query);
    final history = ref.read(recentSearchesProvider.notifier);
    ref
        .read(libraryRepositoryProvider)
        .addRecentSearch(query, SearchHistoryType.sidebar)
        .then((entry) {
          if (entry != null) return history.record(entry);
        });
  }

  void _selectRecent(SearchHistoryEntry entry) {
    FocusScope.of(context).unfocus();
    setState(() {
      _draft = entry.query;
      _query = entry.query;
    });
  }

  void _removeRecent(SearchHistoryEntry entry) {
    final history = ref.read(recentSearchesProvider.notifier);
    ref
        .read(libraryRepositoryProvider)
        .removeRecentSearches([entry.id])
        .then((_) => history.remove([entry.id]));
  }

  void _clearRecents() {
    final history = ref.read(recentSearchesProvider.notifier);
    ref
        .read(libraryRepositoryProvider)
        .clearRecentSearches()
        .then((_) => history.clear());
  }

  @override
  Widget build(BuildContext context) {
    const controlHeight = 48.0;
    final i18n = context.smPlayerI18n;
    final history = latestSearchHistoryEntries(
      ref.watch(recentSearchesProvider).valueOrNull ?? const [],
      SearchHistoryType.sidebar,
    );
    final managingHistory = _editingHistory && history.isNotEmpty;
    final query = _draft.trim().toLowerCase();
    final suggestions = [
      for (final entry in history)
        if (managingHistory || entry.query.toLowerCase().contains(query)) entry,
    ];
    final showSuggestions =
        managingHistory ||
        _query.isEmpty ||
        _draft.trim() != _query ||
        (_focused && suggestions.isNotEmpty);
    return Scaffold(
      backgroundColor: ShellThemeColors.of(context).workspaceSolidSurface,
      body: SafeArea(
        left: false,
        top: false,
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: widget.trailingInset),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Offstage(
                      offstage: showSuggestions,
                      child: TickerMode(
                        enabled: !showSuggestions,
                        child: SearchPage(
                          query: _query,
                          activeType: null,
                          standalone: true,
                        ),
                      ),
                    ),
                    if (showSuggestions)
                      if (suggestions.isEmpty)
                        if (query.isEmpty)
                          Center(child: Text(i18n.t('search.enterKeyword')))
                        else
                          Align(
                            alignment: Alignment.topCenter,
                            child: ListTile(
                              leading: const Icon(Icons.search),
                              title: Text(_draft.trim()),
                              onTap: _submit,
                            ),
                          )
                      else
                        _DuoRecentSearchTags(
                          entries: suggestions,
                          i18n: i18n,
                          managing: managingHistory,
                          onToggleManage: () {
                            FocusScope.of(context).unfocus();
                            setState(() => _editingHistory = !managingHistory);
                          },
                          onSelect: _selectRecent,
                          onRemove: (entry) {
                            if (history.length == 1) {
                              setState(() => _editingHistory = false);
                            }
                            _removeRecent(entry);
                          },
                          onClear: () {
                            setState(() => _editingHistory = false);
                            _clearRecents();
                          },
                        ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: PageSearchField(
                      value: _draft,
                      hintText: i18n.t('common.search'),
                      focused: _focused,
                      autofocus: true,
                      height: controlHeight,
                      glassSurface: true,
                      centerTextVertically: true,
                      clearTooltip: i18n.t('common.clear'),
                      onChanged: (value) => setState(() => _draft = value),
                      onFocusChanged:
                          (value) => setState(() => _focused = value),
                      onSubmitted: _submit,
                      onClear: () => setState(() => _draft = ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  NativeGlassSurface(
                    borderRadius: controlHeight / 2,
                    child: SizedBox.square(
                      dimension: controlHeight,
                      child: IconButton(
                        tooltip: i18n.t('common.close'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DuoRecentSearchTags extends StatelessWidget {
  const _DuoRecentSearchTags({
    required this.entries,
    required this.i18n,
    required this.managing,
    required this.onToggleManage,
    required this.onSelect,
    required this.onRemove,
    required this.onClear,
  });

  final List<SearchHistoryEntry> entries;
  final SmPlayerI18n i18n;
  final bool managing;
  final VoidCallback onToggleManage;
  final ValueChanged<SearchHistoryEntry> onSelect;
  final ValueChanged<SearchHistoryEntry> onRemove;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  i18n.t('sidebar.recentSearches'),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (managing)
                TextButton(
                  onPressed: onClear,
                  child: Text(i18n.t('common.clear')),
                ),
              TextButton(
                onPressed: onToggleManage,
                child: Text(i18n.t(managing ? 'common.close' : 'common.edit')),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in entries)
                if (managing)
                  InputChip(
                    label: _label(entry),
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    shape: const StadiumBorder(),
                    side: BorderSide.none,
                    deleteButtonTooltipMessage: i18n.t(
                      'sidebar.removeRecentSearch',
                      {'query': entry.query},
                    ),
                    onDeleted: () => onRemove(entry),
                  )
                else
                  ActionChip(
                    label: _label(entry),
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    shape: const StadiumBorder(),
                    side: BorderSide.none,
                    onPressed: () => onSelect(entry),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _label(SearchHistoryEntry entry) =>
      Text(entry.query, maxLines: 1, overflow: TextOverflow.ellipsis);
}
