import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/services/subsonic_models.dart';

/// Keys the Subsonic schema marks optional, which servers leave out.
void main() {
  test('an album without an artist does not fail the whole list', () {
    final list = AlbumsResponse.fromJson({
      'album': [
        {'id': 'a1', 'name': 'Untagged', 'songCount': 1, 'duration': 10},
      ],
    });
    expect(list.album.single.artist, 'Unknown Artist');

    final detail = AlbumResponse.fromJson({
      'id': 'a1',
      'name': 'Untagged',
      'songCount': 0,
      'duration': 0,
    });
    expect(detail.artist, 'Unknown Artist');
  });

  test('an empty library has no artists and no genres', () {
    expect(ArtistsResponse.fromJson({'ignoredArticles': 'The'}).index, isEmpty);
    expect(GenresResponse.fromJson(const {}).genre, isEmpty);
  });
}
