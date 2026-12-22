import 'dart:async';

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/offline_repository.dart';
import 'package:omnisonic/core/repositories/playback_repository.dart'
    show PlaybackState, RepeatMode;
import 'package:omnisonic/features/playback/data/datasources/adaptive_streaming_service.dart';
import 'package:omnisonic/features/playback/data/datasources/audio_player_data_source.dart';
import 'package:omnisonic/features/playback/data/datasources/audio_service_handler.dart';
import 'package:omnisonic/features/playback/data/datasources/platform_audio_player.dart';

import '../../helpers/entity_factories.dart';

/// The queue logic of the audio data source, against a player that only
/// records what it was asked to load.
void main() {
  late _FakePlayer player;
  late _FakeAdaptiveStreaming adaptive;
  late AudioPlayerDataSource source;
  late List<PlaybackState> states;

  setUp(() {
    player = _FakePlayer();
    adaptive = _FakeAdaptiveStreaming();
    source = AudioPlayerDataSource(
      adaptiveStreamingService: adaptive,
      audioPlayer: player,
    );
    states = [];
    source.observePlaybackState().listen(states.add);
  });

  tearDown(() => source.dispose());

  List<String> ids(List<Track> tracks) => [for (final t in tracks) t.id];

  test('shuffle plays every track once, then stops', () async {
    final queue = testTracks(8);
    await source.setQueue(queue);
    await source.play(queue.first);
    await source.setShuffleMode(true);

    final shuffled = source.getCurrentQueue();
    expect(shuffled.first, queue.first);
    expect(shuffled.toSet(), queue.toSet());

    for (var i = 0; i < queue.length - 1; i++) {
      await player.finish();
    }
    expect(player.loaded.toSet(), {for (final t in queue) '/stream/${t.id}'});
    expect(player.loaded, hasLength(queue.length));

    // The last one ends the queue: with repeat off, shuffle stops too.
    await player.finish();
    expect(source.getCurrentTrack(), isNull);
  });

  test(
    'turning shuffle off restores the order around the current track',
    () async {
      final queue = testTracks(6);
      await source.setQueue(queue, startIndex: 2);
      await source.setShuffleMode(true);
      await source.skipToNext();
      final current = source.getCurrentTrack()!;

      await source.setShuffleMode(false);

      expect(ids(source.getCurrentQueue()), ids(queue));
      expect(source.getCurrentState().currentIndex, queue.indexOf(current));
    },
  );

  test('a track that fails to load is skipped, not the end', () async {
    final queue = [
      testTrack(id: 'server1_a', title: 'A'),
      testTrack(id: 'server1_bad', title: 'Broken'),
      testTrack(id: 'server1_c', title: 'C'),
    ];
    player.failing.add('/stream/${queue[1].id}');
    await source.setQueue(queue);
    await source.play(queue.first);

    await player.finish();

    expect(source.getCurrentTrack()!.id, 'server1_c');
    expect(player.playing, isTrue);
    expect(states.map((s) => s.error).whereType<String>(), [
      'Skipped "Broken": it could not be played.',
    ]);
  });

  test('when nothing left can play, playback stops and says so', () async {
    final queue = [
      testTrack(id: 'server1_a'),
      testTrack(id: 'server1_x'),
      testTrack(id: 'server1_y'),
    ];
    player.failing.addAll([for (final t in queue.skip(1)) '/stream/${t.id}']);
    await source.setQueue(queue);
    await source.play(queue.first);

    await player.finish();

    expect(source.getCurrentTrack(), isNull);
    expect(
      states.last.error ?? states.map((s) => s.error).whereType<String>().last,
      "Couldn't play any of the remaining tracks.",
    );
  });

  test('removing the only track empties the queue cleanly', () async {
    await source.setQueue([testTrack()]);

    final result = await source.removeFromQueue(0);
    await pumpEventQueue();

    expect(result.isSuccess, isTrue);
    expect(source.getCurrentQueue(), isEmpty);
    expect(states.last.queue, isEmpty);
  });

  test('an empty queue can be set', () async {
    final result = await source.setQueue(const []);

    expect(result.isSuccess, isTrue);
    expect(source.getCurrentQueue(), isEmpty);
  });

  test('"play next" into an empty queue makes it the first track', () async {
    await source.insertInQueue(testTrack(), 0);

    final state = source.getCurrentState();
    expect(state.queue, hasLength(1));
    expect(state.currentIndex, 0);
  });

  test('repeat all wraps round to the first track', () async {
    final queue = testTracks(2);
    await source.setQueue(queue, startIndex: 1);
    await source.play(queue[1]);
    await source.setRepeatMode(RepeatMode.all);

    await player.finish();

    expect(source.getCurrentTrack(), queue.first);
  });

  test('skipping fast lands on the track asked for', () async {
    final queue = testTracks(8);
    await source.setQueue(queue);
    await source.play(queue.first);
    player.loadTime = const Duration(milliseconds: 5);

    // Each load interrupts the one before, the way just_audio does it.
    await Future.wait([
      source.skipToNext(),
      source.skipToNext(),
      source.skipToNext(),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(source.getCurrentTrack(), queue[3]);
    expect(source.getCurrentState().currentIndex, 3);
    expect(player.playing, isTrue);
    expect(states.map((s) => s.error).whereType<String>(), isEmpty);
  });

  test('a queue replaced while loading does not come back', () async {
    final old = testTracks(2);
    final chosen = testTracks(2, serverId: 'server2');
    player.loadTime = const Duration(milliseconds: 5);

    final first = source.setQueue(old);
    final second = source.setQueue(chosen);

    expect((await first).failureOrNull, isA<PlaybackSupersededFailure>());
    expect((await second).isSuccess, isTrue);
    expect(source.getCurrentTrack(), chosen.first);
  });

  test('a file is streamed as it is unless quality has to go down', () async {
    // An Opus file at 160 kbps maps to `low`: asking for "low" turned it
    // into a 128 kbps MP3 with nothing limiting the quality.
    await source.setQueue([testTrack(quality: AudioQuality.low)]);
    expect(Uri.parse(player.urls.last).queryParameters, isEmpty);

    adaptive.recommended = AudioQuality.medium;
    await source.setQueue([testTrack(quality: AudioQuality.lossless)]);
    expect(Uri.parse(player.urls.last).queryParameters, {
      'maxBitRate': '192',
      'format': 'mp3',
    });
  });

  test('a format the platform cannot decode is converted', () async {
    player.undecodable.add('/stream/server1_t1');

    final result = await source.setQueue([testTrack()]);

    expect(result.isSuccess, isTrue);
    expect(Uri.parse(player.urls.single).queryParameters['format'], 'mp3');
  });

  test('a downloaded track plays from its file, else streams', () async {
    source = AudioPlayerDataSource(
      adaptiveStreamingService: adaptive,
      offlineRepository: _FakeDownloads({'server1_t1': '/music/t1.mp3'}),
      audioPlayer: player,
    );

    await source.setQueue([testTrack()]);
    expect(player.loaded, ['/music/t1.mp3']);

    player.failing.add('/music/t1.mp3');
    await source.setQueue([testTrack()]);
    expect(player.loaded.last, '/stream/server1_t1');
  });

  test('a track that failed to load is loaded again by play', () async {
    final track = testTrack();
    player.failing.add('/stream/${track.id}');
    expect((await source.setQueue([track])).isFailure, isTrue);

    player.failing.clear();
    await source.resume();

    expect(player.loaded, ['/stream/${track.id}']);
    expect(player.playing, isTrue);
  });

  test('the position moving does not publish the whole state', () async {
    final handler = AudioServiceHandler(audioPlayerDataSource: source);
    addTearDown(handler.dispose);
    final queue = testTracks(2);
    await source.setQueue(queue);
    await source.play(queue.first);
    await pumpEventQueue();
    states.clear();
    final items = <MediaItem?>[];
    handler.mediaItem.skip(1).listen(items.add);

    for (var i = 1; i <= 50; i++) {
      player.moveTo(Duration(milliseconds: 200 * i));
    }
    await pumpEventQueue();

    expect(states, isEmpty);
    // Asked for, it is where the player is now.
    expect(source.getCurrentState().position, const Duration(seconds: 10));

    // Pausing, here by the system, is published, with the same media item.
    await player.pause();
    await pumpEventQueue();
    expect(states.last.isPlaying, isFalse);
    expect(states.last.position, const Duration(seconds: 10));
    expect(items, isEmpty);

    await source.skipToNext();
    await pumpEventQueue();
    expect(items.map((item) => item!.id), [queue[1].id]);

    // Stopping clears the platform's copy, so the same track is sent again.
    await source.stop();
    await source.play(queue[1]);
    await pumpEventQueue();
    expect(items.map((item) => item!.id), [queue[1].id, queue[1].id]);
  });

  test('a queue set while shuffled goes back to its own order', () async {
    final queue = testTracks(10);
    await source.setShuffleMode(true);
    await source.setQueue(queue);
    await source.play(queue.first);

    await source.setShuffleMode(false);

    expect(ids(source.getCurrentQueue()), ids(queue));
  });

  test('jumping within a shuffled queue does not reshuffle it', () async {
    final queue = testTracks(10);
    await source.setShuffleMode(true);
    await source.setQueue(queue);
    final shown = source.getCurrentQueue();

    await source.setQueue(shown, startIndex: 4);

    expect(ids(source.getCurrentQueue()), ids(shown));
    expect(source.getCurrentTrack(), shown[4]);
    await source.setShuffleMode(false);
    expect(ids(source.getCurrentQueue()), ids(queue));
  });

  test('clearing the queue keeps the current track playing', () async {
    final queue = testTracks(4);
    await source.setQueue(queue, startIndex: 1);
    await source.play(queue[1]);

    await source.clearQueue();

    expect(source.getCurrentQueue(), [queue[1]]);
    expect(source.getCurrentTrack(), queue[1]);
    expect(source.getCurrentState().currentIndex, 0);
    expect(player.playing, isTrue);
  });
}

/// Loads by recording the URL; fails URLs in [failing]; [finish] ends the
/// current track the way the real players report it.
class _FakePlayer implements PlatformAudioPlayer {
  /// URL paths, i.e. `/stream/{trackId}` for the test tracks.
  final loaded = <String>[];
  final urls = <String>[];

  /// How long a load takes; a newer load or a stop interrupts it.
  Duration loadTime = Duration.zero;
  int _load = 0;
  final failing = <String>{};

  /// Paths that only load once converted by the server.
  final undecodable = <String>{};
  final _states = StreamController<PlayerState>.broadcast(sync: true);
  final _playing = StreamController<bool>.broadcast(sync: true);
  final _positions = StreamController<Duration>.broadcast(sync: true);
  bool _isPlaying = false;

  @override
  bool get playing => _isPlaying;
  set playing(bool value) {
    if (value == _isPlaying) return;
    _isPlaying = value;
    _playing.add(value);
  }

  void moveTo(Duration position) {
    this.position = position;
    _positions.add(position);
  }

  Future<void> finish() async {
    _states.add(PlayerState.completed);
    // Let the data source's completion handling, and the state updates it
    // publishes, run to their end.
    await pumpEventQueue();
  }

  @override
  Future<void> setUrl(String url) async {
    // The data source adds quality parameters to the track's URL.
    final path = Uri.parse(url).path;
    if (failing.contains(path)) throw Exception('404 for $url');
    if (undecodable.contains(path) && !url.contains('format=')) {
      throw Exception('Cannot Open');
    }
    final load = ++_load;
    if (loadTime > Duration.zero) await Future<void>.delayed(loadTime);
    if (load != _load) throw Exception('Loading interrupted');
    loaded.add(path);
    urls.add(url);
  }

  @override
  Future<void> setFilePath(String path) => setUrl(path);

  @override
  Future<void> play() async => playing = true;

  @override
  Future<void> pause() async => playing = false;

  @override
  Future<void> stop() async {
    _load++;
    playing = false;
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<Duration> get positionStream => _positions.stream;

  @override
  Stream<Duration?> get durationStream => const Stream.empty();

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;

  @override
  Duration position = Duration.zero;

  @override
  Duration? get duration => null;

  @override
  void dispose() => _states.close();
}

class _FakeDownloads extends Fake implements OfflineRepository {
  _FakeDownloads(this.files);

  /// File paths by track ID.
  final Map<String, String> files;

  @override
  Future<Result<bool>> isTrackCached(String trackId) async =>
      ResultHelper.success(files.containsKey(trackId));

  @override
  Future<Result<CacheEntry?>> getCachedEntry(String trackId) async =>
      ResultHelper.success(
        CacheEntry(
          trackId: trackId,
          filePath: files[trackId]!,
          fileSize: 1,
          cachedAt: DateTime(2026),
          lastAccessed: DateTime(2026),
          isComplete: true,
        ),
      );
}

class _FakeAdaptiveStreaming implements AdaptiveStreamingService {
  /// What the network and the user's cap allow.
  AudioQuality recommended = AudioQuality.ultra;

  @override
  Stream<AudioQuality> observeRecommendedQuality() => const Stream.empty();

  @override
  Future<Result<AudioQuality>> getOptimalQuality(Track track) async =>
      ResultHelper.success(
        track.quality.qualityScore < recommended.qualityScore
            ? track.quality
            : recommended,
      );

  @override
  void reportBufferingStatus(bool isBuffering) {}

  @override
  void reportBufferLevel(int bufferPercentage) {}

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
