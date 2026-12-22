import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/services/deduplication_engine.dart';
import 'package:omnisonic/core/utils/album_grouping.dart';
import 'package:omnisonic/core/utils/artist_grouping.dart';

import '../../helpers/entity_factories.dart';

/// Names outside ASCII used to normalize to '', so they all matched.
void main() {
  test('artists in other scripts stay separate', () {
    final result = dedupeArtists([
      testArtist(id: 's1_1', name: 'Кино'),
      testArtist(id: 's1_2', name: 'Аквариум'),
      testArtist(id: 's1_3', name: '椎名林檎'),
      testArtist(id: 's1_4', name: '!!!'),
      testArtist(id: 's1_5', name: '+/-'),
    ], const []);

    expect(result.artists, hasLength(5));
  });

  test('the same artist on two servers still merges', () {
    final result = dedupeArtists([
      testArtist(id: 's1_1', name: 'Кино'),
      testArtist(id: 's2_1', name: 'КИНО', serverId: 's2'),
      testArtist(id: 's1_2', name: 'AC/DC'),
      testArtist(id: 's2_2', name: 'ACDC', serverId: 's2'),
    ], const []);

    expect(result.artists, hasLength(2));
  });

  test('albums of one artist and year in other scripts stay separate', () {
    final result = dedupeAlbumsByServer([
      testAlbum(id: 's1_1', title: '無罪モラトリアム'),
      testAlbum(id: 's1_2', title: '勝訴ストリップ'),
    ]);

    expect(result.albums, hasLength(2));
  });

  test('different songs in other scripts are not copies of each other', () {
    final groups = DeduplicationEngine().detectDuplicates([
      testTrack(id: 's1_1', title: 'Звезда', artist: 'Кино', album: 'Альбом'),
      testTrack(
        id: 's2_1',
        title: '丸の内サディスティック',
        artist: '椎名林檎',
        album: '無罪モラトリアム',
        serverId: 's2',
      ),
    ]);

    expect(groups, isEmpty);
  });
}
