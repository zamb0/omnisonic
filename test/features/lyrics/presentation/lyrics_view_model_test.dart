import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/lyrics_repository.dart';
import 'package:omnisonic/features/lyrics/presentation/viewmodels/lyrics_view_model.dart';

import '../../../helpers/entity_factories.dart';

void main() {
  test(
    'slow lyrics of a skipped track do not replace the current ones',
    () async {
      final repository = _FakeLyricsRepository();
      final viewModel = LyricsViewModel(repository);
      final first = testTrack(id: 's_1', title: 'First');
      final second = testTrack(id: 's_2', title: 'Second');

      unawaited(viewModel.setTrack(first));
      await pumpEventQueue();
      unawaited(viewModel.setTrack(second));
      await pumpEventQueue();

      repository.requests['s_2']!.complete(_lyrics('Second'));
      await pumpEventQueue();
      repository.requests['s_1']!.complete(_lyrics('First'));
      await pumpEventQueue();

      expect(viewModel.lyrics!.title, 'Second');
      expect(viewModel.isLoading, isFalse);
    },
  );
}

LyricsData _lyrics(String title) => LyricsData(
  title: title,
  artist: 'A',
  source: LyricsSource.lrclib,
  type: LyricsType.unsynced,
  raw: title,
  fetchedAt: DateTime(2026),
);

class _FakeLyricsRepository implements LyricsRepository {
  final requests = <String, Completer<LyricsData?>>{};

  @override
  Future<Result<LyricsData?>> getBestLyrics(
    Track track, {
    LyricsSource? preferredSource,
  }) async =>
      ResultHelper.success(await (requests[track.id] = Completer()).future);

  @override
  Future<Result<LyricsSource?>> getPreferredSource() async =>
      ResultHelper.success(null);

  @override
  Future<Result<LyricsOverride?>> getOverride(String trackId) async =>
      ResultHelper.success(null);

  @override
  Future<Result<int>> getOffsetMs(String trackId) async =>
      ResultHelper.success(0);

  @override
  Future<Result<LyricsData?>> getCachedLyrics(String trackId) async =>
      ResultHelper.success(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
