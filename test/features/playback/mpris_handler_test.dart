import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/repositories/playback_repository.dart';
import 'package:omnisonic/features/playback/data/datasources/audio_player_data_source.dart';
import 'package:omnisonic/features/playback/data/datasources/mpris_handler.dart';

import '../../helpers/entity_factories.dart';

void main() {
  const player = 'org.mpris.MediaPlayer2.Player';

  test('metadata and position work for IDs D-Bus paths do not allow', () async {
    final source = _FakeSource();
    final handler = MprisHandler(audioPlayerDataSource: source);

    final all =
        await handler.getAllProperties(player) as DBusGetAllPropertiesResponse;
    final properties = (all.returnValues.single as DBusDict)
        .asStringVariantDict();
    expect(
      properties['Metadata']!.asStringVariantDict()['xesam:title'],
      const DBusString('Test Track'),
    );

    source.position = const Duration(seconds: 42);
    final position = await handler.getProperty(player, 'Position');
    expect(
      (position.returnValues.single as DBusVariant).value,
      const DBusInt64(42000000),
    );
  });
}

class _FakeSource implements AudioPlayerDataSource {
  Duration position = Duration.zero;

  @override
  PlaybackState getCurrentState() => PlaybackState(
    isPlaying: true,
    currentTrack: testTrack(id: 'server1_tr-12.a/b'),
    position: position,
    duration: const Duration(minutes: 3),
    queue: const [],
    currentIndex: 0,
    repeatMode: RepeatMode.none,
    shuffleEnabled: false,
    volume: 1,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
