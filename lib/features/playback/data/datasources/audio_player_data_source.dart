import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:rxdart/rxdart.dart';

import '../../../../core/entities/entities.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/repositories/offline_repository.dart';
import '../../../../core/repositories/playback_repository.dart'
    show PlaybackState, RepeatMode;
import '../../../../core/utils/app_log.dart';
import 'adaptive_streaming_service.dart';
import 'platform_audio_player.dart';

/// Data source for audio playback using platform-specific audio players
class AudioPlayerDataSource {
  AudioPlayerDataSource({
    AdaptiveStreamingService? adaptiveStreamingService,
    OfflineRepository? offlineRepository,
    @visibleForTesting PlatformAudioPlayer? audioPlayer,
  }) : _adaptiveStreamingService =
           adaptiveStreamingService ?? AdaptiveStreamingService(),
       _offlineRepository = offlineRepository,
       _audioPlayer = audioPlayer ?? PlatformAudioPlayer() {
    _init();
  }

  final PlatformAudioPlayer _audioPlayer;
  final AdaptiveStreamingService _adaptiveStreamingService;
  final OfflineRepository? _offlineRepository;
  final BehaviorSubject<PlaybackState> _playbackStateController =
      BehaviorSubject<PlaybackState>.seeded(_getInitialState());
  final BehaviorSubject<List<Track>> _queueController =
      BehaviorSubject<List<Track>>.seeded([]);

  List<Track> _currentQueue = [];
  final Random _random = Random();

  /// Read-only copy of [_currentQueue] handed to listeners. Publishing the
  /// working list itself let them observe — and size indices against — the
  /// queue halfway through a remove-then-insert.
  List<Track> _queueSnapshot = const [];

  void _publishQueue() {
    _queueSnapshot = List.unmodifiable(_currentQueue);
    _queueController.add(_queueSnapshot);
  }

  int _currentIndex = 0;
  RepeatMode _repeatMode = RepeatMode.none;
  bool _shuffleEnabled = false;

  /// The queue in its order before shuffle was turned on, to go back to when
  /// it is turned off.
  List<Track>? _unshuffledQueue;

  /// Why the last automatic move to another track failed, reported once with
  /// the next state update.
  String? _pendingError;
  double _volume = 1.0;
  Track? _currentTrack;

  /// Counts the requests to load a track. A load whose number is no longer
  /// the last one was overtaken: the player reports it as interrupted, which
  /// must not be taken for a track that cannot be played.
  int _loadId = 0;

  /// Whether [_currentTrack] could not be loaded, so playing it again has to
  /// load it first.
  bool _loadFailed = false;
  late StreamSubscription<AudioQuality> _qualitySubscription;

  static PlaybackState _getInitialState() => PlaybackState(
    isPlaying: false,
    currentTrack: null,
    position: Duration.zero,
    duration: Duration.zero,
    queue: const [],
    currentIndex: 0,
    repeatMode: RepeatMode.none,
    shuffleEnabled: false,
    volume: 1.0,
  );

  void _init() {
    // Listen to player state changes
    _audioPlayer.playerStateStream.listen((playerState) {
      _updatePlaybackState();

      // Report buffering status to adaptive streaming service
      final isBuffering =
          playerState == PlayerState.buffering ||
          playerState == PlayerState.loading;
      _adaptiveStreamingService.reportBufferingStatus(isBuffering);
    });

    // Play and pause, also when the system does it (a call, headphones
    // unplugged). The position is deliberately not a reason to publish: it
    // ticks five times a second, and every state goes to the media session,
    // which reloads the artwork, and to the whole UI. It has its own stream,
    // [observePosition].
    _audioPlayer.playingStream.listen((_) => _updatePlaybackState());

    // Listen to duration changes
    _audioPlayer.durationStream.listen((duration) {
      _updatePlaybackState();
    });

    // Handle playback completion
    _audioPlayer.playerStateStream.listen((processingState) {
      if (processingState == PlayerState.completed) {
        _handleTrackCompletion();
      }
    });

    // Listen to buffer position for adaptive streaming
    _audioPlayer.positionStream.listen((position) {
      _reportBufferHealth(position);
    });

    // Listen to adaptive quality changes
    _qualitySubscription = _adaptiveStreamingService
        .observeRecommendedQuality()
        .listen((quality) {
          _handleQualityChange(quality);
        });

    // Set initial volume
    _audioPlayer.setVolume(_volume);
  }

  /// Plays a specific track
  Future<Result<void>> play(Track track) async {
    var load = _loadId;
    try {
      // If it's a different track, load it first
      if (_currentTrack?.id != track.id || _loadFailed) {
        load = ++_loadId;
        await _loadTrack(track, load);
      }

      await _audioPlayer.play();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      if (load != _loadId) {
        return ResultHelper.failure(const PlaybackSupersededFailure());
      }
      return ResultHelper.failure(UnknownFailure('Failed to play track: $e'));
    }
  }

  /// Pauses the current playback
  Future<Result<void>> pause() async {
    try {
      await _audioPlayer.pause();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to pause playback: $e'),
      );
    }
  }

  /// Resumes the current playback
  Future<Result<void>> resume() async {
    final current = _currentTrack;
    if (current != null && _loadFailed) return play(current);
    try {
      await _audioPlayer.play();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to resume playback: $e'),
      );
    }
  }

  /// Stops the current playback
  Future<Result<void>> stop() async {
    _loadId++;
    _loadFailed = false;
    try {
      await _audioPlayer.stop();
      _currentTrack = null;
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to stop playback: $e'),
      );
    }
  }

  /// Seeks to a specific position in the current track
  Future<Result<void>> seek(Duration position) async {
    try {
      await _audioPlayer.seek(position);
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(UnknownFailure('Failed to seek: $e'));
    }
  }

  /// Skips to the next track in the queue
  Future<Result<void>> skipToNext() async {
    try {
      final nextIndex = _getNextTrackIndex();
      if (nextIndex != null) await _playFrom(nextIndex);
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(UnknownFailure('Failed to skip to next: $e'));
    }
  }

  /// Skips to the previous track in the queue
  Future<Result<void>> skipToPrevious() async {
    try {
      final previousIndex = _getPreviousTrackIndex();
      if (previousIndex != null) await _playFrom(previousIndex);
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to skip to previous: $e'),
      );
    }
  }

  /// Sets the playback queue
  Future<Result<void>> setQueue(
    List<Track> tracks, {
    int startIndex = 0,
  }) async {
    final load = ++_loadId;
    try {
      // clamp(0, -1) throws: an empty queue simply has no current track.
      final index = tracks.isEmpty ? 0 : startIndex.clamp(0, tracks.length - 1);
      final isJump = _shuffleEnabled && _isSameQueue(tracks, index);
      if (isJump) {
        // The entry played may be another server's copy of the one it
        // replaces: the original order has to know it too.
        final replaced = _currentQueue[index].id;
        _unshuffledQueue = [
          for (final track in _unshuffledQueue ?? _currentQueue)
            track.id == replaced ? tracks[index] : track,
        ];
      } else {
        // A new queue replaces the one shuffle would restore.
        _unshuffledQueue = _shuffleEnabled ? List.of(tracks) : null;
      }
      _currentQueue = List.of(tracks);
      _currentIndex = index;
      if (_shuffleEnabled && !isJump) _shuffleUpcoming();
      _publishQueue();

      if (_currentQueue.isNotEmpty) {
        await _loadTrack(_currentQueue[_currentIndex], load);
      }

      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      if (load != _loadId) {
        return ResultHelper.failure(const PlaybackSupersededFailure());
      }
      return ResultHelper.failure(UnknownFailure('Failed to set queue: $e'));
    }
  }

  /// Whether [tracks] is the current queue, apart from the entry at [index]
  /// about to be played: a jump within the queue rather than a new one.
  bool _isSameQueue(List<Track> tracks, int index) {
    if (tracks.isEmpty || tracks.length != _currentQueue.length) return false;
    for (var i = 0; i < tracks.length; i++) {
      if (i != index && tracks[i].id != _currentQueue[i].id) return false;
    }
    return true;
  }

  /// Adds a track to the end of the queue
  Future<Result<void>> addToQueue(Track track) async {
    try {
      _currentQueue.add(track);
      _unshuffledQueue?.add(track);
      _publishQueue();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(UnknownFailure('Failed to add to queue: $e'));
    }
  }

  /// Inserts a track at a specific position in the queue
  Future<Result<void>> insertInQueue(Track track, int index) async {
    try {
      final wasEmpty = _currentQueue.isEmpty;
      final insertIndex = index.clamp(0, _currentQueue.length);
      _currentQueue.insert(insertIndex, track);
      _unshuffledQueue?.add(track);

      // Adjust current index if insertion affects it. Into an empty queue
      // the track becomes the first one: bumping the index pointed it past
      // the end of the queue.
      if (!wasEmpty && insertIndex <= _currentIndex) {
        _currentIndex++;
      }

      _publishQueue();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to insert in queue: $e'),
      );
    }
  }

  /// Removes a track from the queue
  Future<Result<void>> removeFromQueue(int index) async {
    try {
      if (index < 0 || index >= _currentQueue.length) {
        return ResultHelper.failure(
          ValidationFailure('Invalid queue index: $index'),
        );
      }

      final removed = _currentQueue.removeAt(index);
      _unshuffledQueue?.remove(removed);

      // Adjust current index if removal affects it
      if (index < _currentIndex) {
        _currentIndex--;
      } else if (index == _currentIndex) {
        // If we removed the current track, stop playback
        await stop();
        // clamp(0, -1) throws once the last track is gone.
        _currentIndex = _currentQueue.isEmpty
            ? 0
            : _currentIndex.clamp(0, _currentQueue.length - 1);
      }

      _publishQueue();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to remove from queue: $e'),
      );
    }
  }

  /// Clears the queue, except for the current track, which keeps playing
  Future<Result<void>> clearQueue() async {
    try {
      final current = _currentTrack;
      _currentQueue = [?current];
      _unshuffledQueue = null;
      _currentIndex = 0;
      _publishQueue();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(UnknownFailure('Failed to clear queue: $e'));
    }
  }

  /// Shuffles the current queue
  Future<Result<void>> shuffleQueue() async {
    try {
      if (_currentQueue.isEmpty) return ResultHelper.success(null);

      // Save current track
      final currentTrack = _currentTrack;

      // Shuffle the queue
      _currentQueue.shuffle();

      // Find the new index of the current track
      if (currentTrack != null) {
        _currentIndex = _currentQueue.indexWhere(
          (track) => track.id == currentTrack.id,
        );
        if (_currentIndex == -1) _currentIndex = 0;
      }

      _publishQueue();
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to shuffle queue: $e'),
      );
    }
  }

  /// Sets the repeat mode
  Future<Result<void>> setRepeatMode(RepeatMode mode) async {
    try {
      _repeatMode = mode;
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to set repeat mode: $e'),
      );
    }
  }

  /// Sets the shuffle mode
  ///
  /// On, the tracks after the current one are put in a random order — every
  /// track still plays once, and the queue shows what comes next. Off, the
  /// order from before goes back, with the current track where it was.
  Future<Result<void>> setShuffleMode(bool enabled) async {
    try {
      if (enabled != _shuffleEnabled && _currentQueue.isNotEmpty) {
        if (enabled) {
          _unshuffledQueue = List.of(_currentQueue);
          _shuffleUpcoming();
        } else {
          _restoreUnshuffledOrder();
        }
        _publishQueue();
      }
      _shuffleEnabled = enabled;
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(
        UnknownFailure('Failed to set shuffle mode: $e'),
      );
    }
  }

  /// Sets the playback volume (0.0 to 1.0)
  Future<Result<void>> setVolume(double volume) async {
    try {
      _volume = volume.clamp(0.0, 1.0);
      await _audioPlayer.setVolume(_volume);
      _updatePlaybackState();
      return ResultHelper.success(null);
    } catch (e) {
      return ResultHelper.failure(UnknownFailure('Failed to set volume: $e'));
    }
  }

  /// Observes the current playback state
  Stream<PlaybackState> observePlaybackState() =>
      _playbackStateController.stream;

  /// Observes the current playback position
  Stream<Duration> observePosition() => _audioPlayer.positionStream;

  /// Observes the current queue
  Stream<List<Track>> observeQueue() => _queueController.stream;

  /// Gets the current playback state
  PlaybackState getCurrentState() => _buildState();

  /// Gets the current queue
  List<Track> getCurrentQueue() => List.from(_currentQueue);

  /// Gets the current track
  Track? getCurrentTrack() => _currentTrack;

  /// Loads a track into the audio player: the downloaded file if there is one,
  /// otherwise the stream.
  ///
  /// [load] is this request's number, taken from [_loadId] by the caller.
  /// Throws when nothing could be loaded or a newer request took over; the
  /// caller tells the two apart by comparing [load] with [_loadId].
  Future<void> _loadTrack(Track track, int load) async {
    final previousTrack = _currentTrack;
    _currentTrack = track;
    _loadFailed = false;

    try {
      if (previousTrack != null && previousTrack.id != track.id) {
        await _audioPlayer.stop();
      }

      // Get optimal quality for current network conditions
      final qualityResult = await _adaptiveStreamingService.getOptimalQuality(
        track,
      );
      final optimalQuality = qualityResult.fold(
        (_) => track.quality, // Fallback to track's original quality
        (quality) => quality,
      );
      final isLimited =
          optimalQuality.qualityScore < track.quality.qualityScore;

      AppLog.info('Loading track for playback');
      AppLog.debug('Selected playback quality: $optimalQuality');

      final file = await _downloadedFile(track);
      await _loadFirst(load, [
        if (file != null) () => _audioPlayer.setFilePath(file),
        if (!isLimited) () => _audioPlayer.setUrl(track.streamUrl),
        // Also the way out for formats this platform cannot decode, such as
        // Opus on iOS.
        () => _audioPlayer.setUrl(_transcodedUrl(track, optimalQuality)),
      ]);
    } catch (_) {
      if (load == _loadId) _loadFailed = true;
      rethrow;
    }
  }

  /// Tries [sources] in order until one loads, throwing the last one's error.
  Future<void> _loadFirst(
    int load,
    List<Future<void> Function()> sources,
  ) async {
    for (final (i, source) in sources.indexed) {
      if (load != _loadId) break;
      try {
        await source();
        break;
      } catch (e) {
        if (load != _loadId || i == sources.length - 1) rethrow;
        AppLog.warn('Source ${i + 1} of the track failed, trying another: $e');
      }
    }
    if (load != _loadId) throw StateError('A newer track was requested');
  }

  /// The path of [track]'s downloaded file, if it is there.
  Future<String?> _downloadedFile(Track track) async {
    final offline = _offlineRepository;
    if (offline == null) return track.isCached ? track.cachePath : null;
    final isDownloaded = (await offline.isTrackCached(track.id)).valueOrNull;
    if (isDownloaded != true) return null;
    return (await offline.getCachedEntry(track.id)).valueOrNull?.filePath;
  }

  /// [track]'s stream converted by the server to an MP3 of [quality].
  String _transcodedUrl(Track track, AudioQuality quality) {
    final uri = Uri.parse(track.streamUrl);
    final maxBitRate = switch (quality) {
      AudioQuality.low => '128',
      AudioQuality.medium => '192',
      AudioQuality.high || AudioQuality.lossless || AudioQuality.ultra => '320',
    };
    return uri
        .replace(
          queryParameters: {
            ...uri.queryParameters,
            'maxBitRate': maxBitRate,
            'format': 'mp3',
          },
        )
        .toString();
  }

  /// Reports buffer health to adaptive streaming service
  void _reportBufferHealth(Duration bufferedPosition) {
    if (_currentTrack != null && _audioPlayer.duration != null) {
      final totalDuration = _audioPlayer.duration!;
      final bufferPercentage = totalDuration.inMilliseconds > 0
          ? (bufferedPosition.inMilliseconds * 100) ~/
                totalDuration.inMilliseconds
          : 0;

      _adaptiveStreamingService.reportBufferLevel(bufferPercentage);
    }
  }

  /// Handles quality changes from adaptive streaming service
  void _handleQualityChange(AudioQuality newQuality) {
    // Only switch quality if we're currently streaming (not using cached content)
    if (_currentTrack != null &&
        !_currentTrack!.isCached &&
        _audioPlayer.playing) {
      // In a real implementation, you might want to:
      // 1. Check if the quality change is significant enough to warrant a switch
      // 2. Seamlessly switch to the new quality stream
      // 3. Maintain playback position during the switch

      // For now, we'll just log the quality change
      AppLog.debug('Adaptive streaming quality changed to $newQuality');
    }
  }

  /// Gets the adaptive streaming service
  AdaptiveStreamingService get adaptiveStreamingService =>
      _adaptiveStreamingService;

  /// Updates the playback state and notifies listeners
  void _updatePlaybackState() {
    final error = _pendingError;
    _pendingError = null;
    _playbackStateController.add(_buildState(error: error));
  }

  PlaybackState _buildState({String? error}) {
    final fallbackDuration = _currentTrack?.duration ?? Duration.zero;
    final resolvedDuration =
        (_audioPlayer.duration == null ||
            _audioPlayer.duration == Duration.zero)
        ? fallbackDuration
        : _audioPlayer.duration!;

    return PlaybackState(
      isPlaying: _audioPlayer.playing,
      currentTrack: _currentTrack,
      position: _audioPlayer.position,
      duration: resolvedDuration,
      queue: _queueSnapshot,
      currentIndex: _currentIndex,
      repeatMode: _repeatMode,
      shuffleEnabled: _shuffleEnabled,
      volume: _volume,
      error: error,
    );
  }

  /// Handles track completion based on repeat mode
  Future<void> _handleTrackCompletion() async {
    try {
      switch (_repeatMode) {
        case RepeatMode.one:
          // Repeat the current track
          await _audioPlayer.seek(Duration.zero);
          _updatePlaybackState();
          await _audioPlayer.play();
          break;
        case RepeatMode.all:
        case RepeatMode.none:
          // Next track (wrapping round with repeat all), or the end.
          final nextIndex = _getNextTrackIndex();
          if (nextIndex != null) {
            await _playFrom(nextIndex);
          } else {
            await stop();
          }
          break;
      }
    } catch (e) {
      // This runs from a stream listener: an exception here used to go
      // unhandled and leave playback stuck on the finished track.
      AppLog.error('Moving on after a finished track failed: $e');
      _pendingError = "Couldn't play the next track.";
    }
    _updatePlaybackState();
  }

  /// Plays the queue from [index], moving on to the following tracks when
  /// one cannot be loaded (its server is down, the file is gone), so one
  /// bad track does not end playback. Stops once every track has failed.
  Future<void> _playFrom(int index) async {
    var candidate = index;
    for (var attempt = 0; attempt < _currentQueue.length; attempt++) {
      _currentIndex = candidate;
      final track = _currentQueue[candidate];
      final load = ++_loadId;
      try {
        await _loadTrack(track, load);
        await _audioPlayer.play();
        _updatePlaybackState();
        return;
      } catch (e) {
        if (load != _loadId) return;
        AppLog.warn('Skipping "${track.title}", it could not be loaded: $e');
        _pendingError = 'Skipped "${track.title}": it could not be played.';
        final next = _getNextTrackIndex();
        if (next == null || next == index) break;
        candidate = next;
      }
    }
    await stop();
    _pendingError = "Couldn't play any of the remaining tracks.";
    _updatePlaybackState();
  }

  /// Puts the tracks after the current one in a random order.
  void _shuffleUpcoming() {
    if (_currentIndex >= _currentQueue.length - 1) return;
    final upcoming = _currentQueue.sublist(_currentIndex + 1)..shuffle(_random);
    _currentQueue.replaceRange(
      _currentIndex + 1,
      _currentQueue.length,
      upcoming,
    );
  }

  /// Puts the queue back in the order it had before shuffle, keeping tracks
  /// added since (at the end) and the current track as current.
  void _restoreUnshuffledOrder() {
    final original = _unshuffledQueue;
    _unshuffledQueue = null;
    if (original == null) return;

    final remaining = List.of(_currentQueue);
    final restored = <Track>[];
    for (final track in original) {
      // By ID: a favorite or a rating set meanwhile makes the copies unequal.
      final index = remaining.indexWhere((t) => t.id == track.id);
      if (index != -1) restored.add(remaining.removeAt(index));
    }
    restored.addAll(remaining);

    final current = _currentTrack;
    _currentQueue = restored;
    if (current != null) {
      final index = restored.indexWhere((t) => t.id == current.id);
      if (index != -1) _currentIndex = index;
    }
  }

  /// Gets the index of the next track based on current mode
  int? _getNextTrackIndex() {
    if (_currentQueue.isEmpty) return null;

    // Shuffle already put the queue in its random order (see
    // setShuffleMode), so the next track is always the next one. Picking a
    // random index here repeated tracks, skipped others and never reached
    // an end, even with repeat off.
    final nextIndex = _currentIndex + 1;
    if (nextIndex < _currentQueue.length) {
      return nextIndex;
    } else if (_repeatMode == RepeatMode.all) {
      return 0; // Loop back to first track
    }
    return null;
  }

  /// Gets the index of the previous track
  int? _getPreviousTrackIndex() {
    if (_currentQueue.isEmpty) return null;

    final previousIndex = _currentIndex - 1;
    if (previousIndex >= 0) {
      return previousIndex;
    } else if (_repeatMode == RepeatMode.all) {
      return _currentQueue.length - 1; // Loop to last track
    }
    return null;
  }

  /// Disposes of resources
  void dispose() {
    _qualitySubscription.cancel();
    _audioPlayer.dispose();
    _playbackStateController.close();
    _queueController.close();
    _adaptiveStreamingService.dispose();
  }
}
