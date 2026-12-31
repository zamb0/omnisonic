import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/features/ui/presentation/pages/album_detail_page.dart';
import 'package:omnisonic/features/ui/presentation/pages/artist_detail_page.dart';

import '../../helpers/entity_factories.dart';
import '../../helpers/view_model_fakes.dart';
import '../../helpers/widget_harness.dart';

/// #134: with the server unreachable both pages claimed to be empty.
void main() {
  for (final size in [TestSizes.phone, TestSizes.desktop]) {
    testWidgets('album tracks that fail to load offer a retry at $size', (
      tester,
    ) async {
      final library = _FailingLibrary();
      await pumpPage(
        tester,
        AlbumDetailPage(album: testAlbum()),
        size: size,
        viewModels: TestViewModels(library: library),
      );
      expect(find.text('No tracks found'), findsNothing);

      library.fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Test Track'), findsOneWidget);
    });
  }

  testWidgets('artist albums that fail to load offer a retry', (tester) async {
    await pumpPage(
      tester,
      ArtistDetailPage(artist: testArtist()),
      viewModels: TestViewModels(library: _FailingLibrary()),
    );
    expect(find.text('No albums found'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
}

class _FailingLibrary extends FakeMusicLibraryViewModel {
  bool fail = true;

  @override
  Future<Result<List<Track>>> getAlbumTracks(String albumId) async => fail
      ? ResultHelper.failure(NetworkFailure('down'))
      : ResultHelper.success([testTrack()]);

  @override
  Future<Result<List<Album>>> getArtistAlbums(String artistId) async =>
      ResultHelper.failure(NetworkFailure('down'));
}
