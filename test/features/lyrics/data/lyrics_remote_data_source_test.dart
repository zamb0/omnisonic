import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/features/lyrics/data/datasources/lyrics_remote_data_source.dart';

class _StatusAdapter implements HttpClientAdapter {
  _StatusAdapter(this.status, [this.body = '{}']);

  final int status;
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

LyricsRemoteDataSource _source(int status, [String body = '{}']) =>
    LyricsRemoteDataSource(
      dio: Dio()..httpClientAdapter = _StatusAdapter(status, body),
    );

final _track = Track(
  id: 's1_t1',
  serverId: 's1',
  title: 'Caosmosi',
  artist: 'Addict Ameba',
  album: 'Caosmosi',
  duration: const Duration(minutes: 4),
  streamUrl: '',
  quality: AudioQuality.high,
  lastModified: DateTime(2026),
);

void main() {
  test('404 from LRCLIB and lyrics.ovh means no lyrics, not an error', () async {
    final source = _source(404, '{"message":"Failed to find specified track"}');

    expect(await source.getLrclibBySignature(_track), isNull);
    expect(await source.getLrclibById('1'), isNull);
    expect(await source.getLyricsOvh(artist: 'a', title: 't'), isNull);
  });

  test('other HTTP errors still throw', () {
    expect(
      _source(500).getLrclibBySignature(_track),
      throwsA(isA<DioException>()),
    );
  });

  test('200 maps synced lyrics', () async {
    final data = await _source(
      200,
      jsonEncode({'id': 7, 'trackName': 'x', 'syncedLyrics': '[00:01.00] hi'}),
    ).getLrclibById('7');

    expect(data?.type, LyricsType.synced);
    expect(data?.providerId, '7');
  });
}
