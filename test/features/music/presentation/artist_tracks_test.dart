import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/repositories.dart';
import 'package:omnisonic/core/usecases/usecases.dart';
import 'package:omnisonic/features/music/presentation/viewmodels/music_library_view_model.dart';

import '../../../helpers/entity_factories.dart';

void main() {
  test('an artist on two servers has each shared track once', () async {
    final viewModel = MusicLibraryViewModel(
      _FakeMusic(),
      _FakeSync(),
      _FakeSearch(),
    );
    addTearDown(viewModel.dispose);
    await pumpEventQueue();

    final tracks = await viewModel.getArtistTracks('s1_ar');

    expect(tracks.map((t) => t.id), ['s1_a', 's1_b', 's2_c']);
  });

  test('the library counts and lists each shared item once', () async {
    // #140: the sidebar and Home counted every server's copy.
    final viewModel = MusicLibraryViewModel(
      _FakeMusic(),
      _FakeSync(),
      _FakeSearch(),
    );
    addTearDown(viewModel.dispose);
    await pumpEventQueue();

    expect(viewModel.tracks, hasLength(4));
    expect(viewModel.uniqueTracks.map((t) => t.id), ['s1_a', 's1_b', 's2_c']);
    expect(viewModel.uniqueTracks, same(viewModel.uniqueTracks));
    expect(viewModel.trackCount, 3);
    expect(viewModel.albumCount, 1);
    expect(viewModel.artistCount, 1);
  });
}

class _FakeSync extends Fake implements SyncMusicCollectionUseCase {}

class _FakeSearch extends Fake implements SearchMusicUseCase {}

class _FakeMusic implements MusicRepository {
  static final _tracks = {
    's1_ar': [
      testTrack(id: 's1_a', serverId: 's1', artistId: 's1_ar'),
      testTrack(id: 's1_b', serverId: 's1', artistId: 's1_ar'),
    ],
    's2_ar': [
      testTrack(id: 's2_a', serverId: 's2', artistId: 's2_ar'),
      testTrack(id: 's2_c', serverId: 's2', artistId: 's2_ar'),
    ],
  };

  @override
  Stream<UnifiedCollection> observeCollection() => Stream.value(
    UnifiedCollection(
      tracks: [for (final list in _tracks.values) ...list],
      albums: [
        testAlbum(id: 's1_al', serverId: 's1'),
        testAlbum(id: 's2_al', serverId: 's2'),
      ],
      artists: [
        testArtist(id: 's1_ar', serverId: 's1'),
        testArtist(id: 's2_ar', serverId: 's2'),
      ],
      duplicateGroups: const {
        'g': ['s1_a', 's2_a'],
      },
      lastUpdated: DateTime(2026),
    ),
  );

  @override
  Future<Result<List<Track>>> getArtistTracks(String artistId) async =>
      ResultHelper.success(_tracks[artistId]!);

  // The home lists the view model also loads are not under test.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
