import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/features/lyrics/data/datasources/lyrics_cache_data_source.dart';
import 'package:omnisonic/features/lyrics/data/datasources/lyrics_remote_data_source.dart';
import 'package:omnisonic/features/lyrics/data/repositories/lyrics_repository_impl.dart';

import '../../../helpers/entity_factories.dart';

void main() {
  test('lyrics.ovh is tried when LRCLIB does not answer', () async {
    final repository = LyricsRepositoryImpl(
      remoteDataSource: _LrclibDown(),
      cacheDataSource: _FakeCache(),
    );

    final result = await repository.getBestLyrics(testTrack());
    expect(result.valueOrNull!.source, LyricsSource.lyricsOvh);

    // Not when the user asked for LRCLIB only: that is an error to show.
    final only = await repository.getBestLyrics(
      testTrack(),
      preferredSource: LyricsSource.lrclib,
    );
    expect(only.isFailure, isTrue);
  });
}

class _LrclibDown extends Fake implements LyricsRemoteDataSource {
  @override
  Future<LyricsData?> getLrclibBySignature(Track track) async =>
      throw Exception('timeout');

  @override
  Future<LyricsData?> getLyricsOvh({
    required String artist,
    required String title,
  }) async => LyricsData(
    title: title,
    artist: artist,
    source: LyricsSource.lyricsOvh,
    type: LyricsType.unsynced,
    fetchedAt: DateTime(2026),
    raw: 'words',
  );
}

class _FakeCache extends Fake implements LyricsCacheDataSource {
  @override
  Future<void> setCachedLyrics(String trackId, LyricsData data) async {}
}
