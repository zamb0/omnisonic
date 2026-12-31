import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/repositories/repositories.dart';
import 'package:omnisonic/core/usecases/usecases.dart';
import 'package:omnisonic/features/music/presentation/viewmodels/music_library_view_model.dart';
import 'package:omnisonic/features/ui/presentation/pages/favorites_page.dart';
import 'package:omnisonic/features/ui/presentation/widgets/widgets.dart';

import '../../helpers/entity_factories.dart';
import '../../helpers/widget_harness.dart';

/// #141: a track taken out of the favorites stayed in the Starred list.
void main() {
  testWidgets('removing a favorite from Starred takes its row away', (
    tester,
  ) async {
    final models = TestViewModels();
    models.library.emitStarred(tracks: [testTrack(isStarred: true)]);
    await pumpPage(tester, const FavoritesPage(), viewModels: models);
    await tester.tap(find.widgetWithText(Tab, 'Tracks'));
    await tester.pumpAndSettle();

    await tester.longPress(find.byType(TrackRow));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from favorites'));
    await tester.pumpAndSettle();

    expect(find.byType(TrackRow), findsNothing);
  });

  test('the starred list follows a change both ways', () async {
    final viewModel = MusicLibraryViewModel(
      _NoMusic(),
      _FakeSync(),
      _FakeSearch(),
    );
    addTearDown(viewModel.dispose);
    final track = testTrack();

    viewModel.trackStarChanged(track, starred: true);
    viewModel.trackStarChanged(track, starred: true);
    expect(viewModel.starredTracks.single.isStarred, isTrue);

    viewModel.trackStarChanged(track, starred: false);
    expect(viewModel.starredTracks, isEmpty);
  });
}

class _FakeSync extends Fake implements SyncMusicCollectionUseCase {}

class _FakeSearch extends Fake implements SearchMusicUseCase {}

class _NoMusic implements MusicRepository {
  @override
  Stream<UnifiedCollection> observeCollection() => const Stream.empty();

  // The home lists the view model also loads are not under test.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
