import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import '../../i18n/app_i18n.dart';
import 'collection_grid_columns.dart';
import 'command_bar.dart';
import 'local_directory_count.dart';
import 'local_page_shell.dart';
import 'menu_flyout.dart';
import 'collection_card_grid.dart';
import '../../app/loading_state.dart';
import '../../app/workspace_app_bar_portal.dart';

class LocalDirectorySkeleton extends StatelessWidget {
  const LocalDirectorySkeleton({super.key, this.includeHeader = false});
  final bool includeHeader;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final content = SmPlayerSkeletonShimmer(
          child: CustomScrollView(
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            slivers: [
              if (compact && !usesMobileCollectionGrid)
                SliverList.builder(
                  itemCount: 12,
                  itemBuilder:
                      (context, index) => const SizedBox(
                        height: 46,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: Center(
                                  child: SmPlayerSkeletonBlock(
                                    width: 22,
                                    height: 22,
                                    radius: 4,
                                  ),
                                ),
                              ),
                              SizedBox(width: 10),
                              SmPlayerSkeletonBlock(width: 160, height: 14),
                            ],
                          ),
                        ),
                      ),
                )
              else
                SliverToBoxAdapter(
                  child: CollectionCardGrid(
                    children: [
                      for (
                        var i = 0;
                        i <
                            collectionCardLayout(
                                  context,
                                  constraints.maxWidth,
                                ).columns *
                                2;
                        i++
                      )
                        const Padding(
                          padding: EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: SmPlayerSkeletonBlock(
                                  height: 1,
                                  radius: 8,
                                ),
                              ),
                              SizedBox(height: 12),
                              SizedBox(
                                height: 20.25,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SmPlayerSkeletonBlock(
                                    width: 112,
                                    height: 14,
                                  ),
                                ),
                              ),
                              SizedBox(height: 3),
                              SizedBox(
                                height: 16.2,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SmPlayerSkeletonBlock(
                                    width: 80,
                                    height: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
        if (!includeHeader) return content;
        return ClipRect(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!WorkspaceNavigationAppBarScope.of(context))
                const SizedBox(
                  height: 42,
                  child: SmPlayerSkeletonShimmer(
                    child: SmPlayerSkeletonBlock(height: 36, radius: 8),
                  ),
                ),
              if (!WorkspaceNavigationAppBarScope.of(context))
                const SizedBox(height: 12),
              Padding(
                padding: EdgeInsets.only(
                  left: compact ? 8 : 12,
                  right: localPageScrollbarGutter(compact),
                ),
                child: CommandBar(
                  contentSizing: CommandBarContentSizing.intrinsic,
                  overflowReserve: compact ? 44 : 0,
                  overflowLabel: context.smPlayerI18n.t('player.more'),
                  overflowItems: [
                    MenuFlyoutItem(
                      key: 'sort',
                      text: context.smPlayerI18n.t('common.sort'),
                      icon: FluentIcons.arrow_sort_20_regular,
                      disabled: true,
                    ),
                  ],
                  content: const LocalDirectoryCount(loading: true),
                  children: [
                    CommandBarButton(
                      useShuffleIcon: true,
                      label: context.smPlayerI18n.t('nowPlaying.randomPlay'),
                    ),
                    CommandBarButton(
                      icon: FluentIcons.arrow_sync_24_regular,
                      label: context.smPlayerI18n.t(
                        compact
                            ? 'local.updateFolderShort'
                            : 'local.updateFolder',
                      ),
                    ),
                    CommandBarButton(
                      icon: FluentIcons.add_24_regular,
                      label: context.smPlayerI18n.t('local.newFolder'),
                    ),
                    CommandBarButton(
                      icon: FluentIcons.multiselect_ltr_24_regular,
                      label: context.smPlayerI18n.t('albums.multiSelect'),
                    ),
                  ],
                ),
              ),
              SizedBox(height: compact ? 8 : 16),
              Expanded(child: content),
            ],
          ),
        );
      },
    ),
  );
}
