import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/design_system/design_system.dart';
import 'package:omnisonic/core/routing/app_router.dart';
import 'package:omnisonic/features/music/presentation/pages/playlist_management_page.dart';
import 'package:omnisonic/features/servers/presentation/widgets/server_form_dialog.dart';
import 'package:omnisonic/features/ui/presentation/widgets/widgets.dart';

import '../../helpers/entity_factories.dart';
import '../../helpers/widget_harness.dart';

/// #145: small inconsistencies across the app.
void main() {
  for (final (platform, keys) in [
    (TargetPlatform.macOS, '⌘K'),
    (TargetPlatform.windows, 'Ctrl+K'),
  ]) {
    testWidgets('the search field shows $keys', (tester) async {
      await pumpShell(tester, size: TestSizes.desktop);
      expect(find.text(keys), findsOneWidget);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('Sync now sits at the right end of the top bar', (tester) async {
    final models = TestViewModels();
    models.servers.emitServers([testServer()]);
    await pumpShell(tester, size: TestSizes.desktop, viewModels: models);
    final bar = tester.getRect(find.byType(DesktopTopBar));
    final button = tester.getRect(
      find.ancestor(
        of: find.text('Sync now'),
        matching: find.byType(GlassInkButton),
      ),
    );
    expect(bar.right - button.right, lessThan(40));
  });

  testWidgets('the sidebar scrolls with a thumb on desktop', (tester) async {
    // #146: the bar had no scroll position, an assertion in debug.
    final models = TestViewModels();
    models.servers.emitServers([
      for (var i = 0; i < 20; i++) testServer(id: 's$i', name: 'Server $i'),
    ]);
    await pumpShell(tester, size: TestSizes.desktop, viewModels: models);
    final bars = find.ancestor(
      of: find.text('SERVERS'),
      matching: find.byType(Scrollbar),
    );
    expect(bars, findsOneWidget);
    await tester.drag(find.text('SERVERS'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('Sync now is off while a sync runs', (tester) async {
    final models = TestViewModels();
    models.servers.emitServers([testServer()]);
    models.library.emitSyncing(true);
    await pumpShell(
      tester,
      size: TestSizes.desktop,
      viewModels: models,
      settle: false,
    );
    final button = tester.widget<InkWell>(
      find.ancestor(of: find.text('Sync now'), matching: find.byType(InkWell)),
    );
    expect(button.onTap, isNull);
  });

  testWidgets('the sidebar + opens the server form', (tester) async {
    await pumpShell(tester, size: TestSizes.desktop);
    await tester.tap(find.byTooltip('Add server'));
    await tester.pumpAndSettle();
    expect(find.byType(ServerFormDialog), findsOneWidget);
    expect(find.text('stub:${AppRouter.servers}'), findsNothing);
  });

  testWidgets('the library health bar has a height', (tester) async {
    final models = TestViewModels();
    models.library.emitCollection(tracks: testTracks(3));
    await pumpShell(tester, size: TestSizes.desktop, viewModels: models);
    final bar = find.descendant(
      of: find
          .ancestor(
            of: find.text('LIBRARY HEALTH'),
            matching: find.byType(Column),
          )
          .first,
      matching: find.byType(ColoredBox),
    );
    expect(bar, findsNWidgets(3));
    expect(tester.getSize(bar.first).height, 6);
  });

  testWidgets('a filter that hides every playlist says so', (tester) async {
    final models = TestViewModels();
    models.playlists.emitPlaylists([testPlaylist()]);
    await pumpPage(tester, const PlaylistManagementPage(), viewModels: models);

    await tester.tap(find.widgetWithText(FilterChip, 'Public'));
    await tester.pumpAndSettle();

    expect(find.text('No public playlists'), findsOneWidget);
    expect(find.text('New playlist'), findsNothing);
  });
}
