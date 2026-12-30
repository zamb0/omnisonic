import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/search_focus.dart';
import '../../../music/presentation/viewmodels/music_library_view_model.dart';
import '../../../../core/utils/animation_utils.dart';
import '../../../../core/utils/formatters.dart';
import '../../../servers/presentation/viewmodels/server_management_view_model.dart';

/// Desktop content-column header: a glass search field, the last-sync
/// timestamp and a "Sync now" action. Settings are reached through the
/// sidebar's account button — there used to be a second, identical-looking
/// avatar here that did something different.
///
/// The sidebar deliberately carries no search entry of its own — search is a
/// content-area concern in the redesign, reachable from anywhere with
/// ⌘K (Ctrl+K off Apple platforms).
///
/// Transparent over the canvas at rest; once the page has scrolled
/// [scrolledThreshold] px it fades into a glass bar (L2, `fast`), so rows
/// passing underneath do not collide with the controls.
class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({super.key, this.scrolled = false});

  /// Scroll distance after which the bar becomes glass.
  static const double scrolledThreshold = 8;

  /// Whether content has scrolled under the bar.
  final bool scrolled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onSearch = GoRouterState.of(context).uri.path == AppRouter.search;

    final gutter = PageGutter.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, OmnisonicSpacing.sm),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedOpacity(
                  opacity: scrolled ? 1 : 0,
                  duration: AnimationUtils.adjustedDuration(
                    context,
                    AnimationManager.fastDuration,
                  ),
                  child: GlassSurface(
                    intensity: GlassIntensity.pill,
                    borderRadius: BorderRadius.circular(OmnisonicRadius.panel),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          _buildRow(context, scheme, onSearch),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, ColorScheme scheme, bool onSearch) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OmnisonicSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Not on /search, which has its own field: two search boxes on
          // one screen, only one of which works, is a puzzle.
          if (onSearch)
            const SizedBox.shrink()
          else
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: _SearchField(),
              ),
            ),
          // One group, pushed to the right edge: as loose children of a
          // plain row, the width they did not use was a gap after the button.
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Consumer2<MusicLibraryViewModel, ServerManagementViewModel>(
                  builder: (context, viewModel, servers, child) {
                    return Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          right: OmnisonicSpacing.ms,
                        ),
                        child: Text(
                          // Without a server there is no sync to report: it said
                          // "last sync just now" on a fresh install.
                          !servers.hasServers
                              ? 'no servers yet'
                              : viewModel.isSyncing
                              ? 'syncing…'
                              : viewModel.lastUpdated == null
                              ? 'never synced'
                              : 'last sync '
                                    '${formatRelativeTime(viewModel.lastUpdated!)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmnisonicTypography.technical.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Syncs through the library view model, the same path the library
                // page uses, so the "syncing…" label to the left of this button and
                // the in-memory collection both reflect what the button started.
                if (context.select<ServerManagementViewModel, bool>(
                  (vm) => vm.hasServers,
                ))
                  _GlassButton(
                    label: 'Sync now',
                    // A second tap while it runs did nothing.
                    onTap:
                        context.select<MusicLibraryViewModel, bool>(
                          (vm) => vm.isSyncing,
                        )
                        ? null
                        : () => context
                              .read<MusicLibraryViewModel>()
                              .syncCollection(forceRefresh: true),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassInkButton(
      onTap: () {
        SearchFocusRequest.request();
        context.go(AppRouter.search);
      },
      borderRadius: BorderRadius.circular(OmnisonicRadius.full),
      padding: const EdgeInsets.symmetric(
        horizontal: OmnisonicSpacing.md,
        vertical: OmnisonicSpacing.ms,
      ),
      semanticLabel: 'Search',
      child: Row(
        children: [
          Icon(
            OmnisonicIcons.search,
            size: OmnisonicIconSizes.smd,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: OmnisonicSpacing.sm),
          Expanded(
            child: Text(
              'Search albums, artists, tracks — all servers',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OmnisonicTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: OmnisonicSpacing.sm),
          // A key cap, so the shortcut reads as a shortcut and not as part
          // of the placeholder.
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OmnisonicSpacing.xs + OmnisonicSpacing.xxs,
              vertical: OmnisonicSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: OmnisonicSurfaces.of(context).well,
              borderRadius: BorderRadius.circular(OmnisonicRadius.xs),
              border: Border.all(color: OmnisonicSurfaces.of(context).hairline),
            ),
            child: Text(
              // The browser's platform too, on the web.
              switch (Theme.of(context).platform) {
                TargetPlatform.macOS || TargetPlatform.iOS => '⌘K',
                _ => 'Ctrl+K',
              },
              style: OmnisonicTypography.technicalSmall.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small glass-chip button — the redesign's secondary action treatment.
class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassInkButton(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OmnisonicRadius.full),
      padding: const EdgeInsets.symmetric(
        horizontal: OmnisonicSpacing.md,
        vertical: OmnisonicSpacing.ms,
      ),
      child: Text(
        label,
        style: OmnisonicTypography.glassButton.copyWith(
          color: onTap == null ? scheme.onSurfaceVariant : scheme.onSurface,
        ),
      ),
    );
  }
}
