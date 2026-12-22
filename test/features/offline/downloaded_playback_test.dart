import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/database/app_database.dart';
import 'package:omnisonic/core/database/daos/cache_dao.dart';
import 'package:omnisonic/core/database/data_sources/offline_local_data_source.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/repositories.dart';
import 'package:omnisonic/core/services/cache_manager.dart';
import 'package:omnisonic/core/services/download_manager.dart';
import 'package:omnisonic/core/services/source_selection_service.dart';
import 'package:omnisonic/features/offline/data/repositories/offline_repository_impl.dart';

import '../../helpers/entity_factories.dart';

/// Downloads live in the cache table and on disk; playback asks both.
void main() {
  final server = testServer(status: ServerStatus.offline);
  final track = testTrack();

  late AppDatabase database;
  late Directory directory;
  late OfflineLocalDataSource entries;
  late SourceSelectionService selection;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    directory = await Directory.systemTemp.createTemp('omnisonic_test');
    await database.serverDao.insertServer(server, '');
    await database.musicDao.insertTrack(track);
    entries = OfflineLocalDataSource(cacheDao: CacheDao(database));
    selection = SourceSelectionService(
      serverRepository: _FakeServers(server),
      offlineRepository: OfflineRepositoryImpl(
        downloadManager: DownloadManager(dio: Dio()),
        cacheManager: CacheManager(),
        localDataSource: entries,
      ),
    );
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  CacheEntry entry(File file) => CacheEntry(
    trackId: track.id,
    filePath: file.path,
    fileSize: file.lengthSync(),
    cachedAt: DateTime(2026),
    lastAccessed: DateTime(2026),
    isComplete: true,
  );

  test('a downloaded track is available while its server is offline', () async {
    expect((await selection.selectBestSource([track])).isFailure, isTrue);

    final file = File('${directory.path}/a.mp3')..writeAsStringSync('audio');
    await entries.saveCacheEntry(entry(file));
    expect((await selection.selectBestSource([track])).isSuccess, isTrue);

    // The entry alone is not enough: the file has to be there.
    file.deleteSync();
    expect((await selection.selectBestSource([track])).isFailure, isTrue);
  });

  test('downloading a track again replaces its entry', () async {
    final file = File('${directory.path}/a.mp3')..writeAsStringSync('audio');
    await entries.saveCacheEntry(entry(file));
    file.writeAsStringSync('longer audio');

    expect((await entries.saveCacheEntry(entry(file))).isSuccess, isTrue);
    expect(
      (await entries.getCachedEntry(track.id)).valueOrNull!.fileSize,
      'longer audio'.length,
    );
  });

  test('a stored path follows the documents directory', () {
    final moved = OfflineLocalDataSource.relocate(
      entry(
        File('${directory.path}/x')..writeAsStringSync(''),
      ).copyWith(filePath: '/var/OLD/Documents/omnisonic_cache/audio/a.mp3'),
      '/var/NEW/Documents',
    );

    expect(moved.filePath, '/var/NEW/Documents/omnisonic_cache/audio/a.mp3');
  });
}

class _FakeServers extends Fake implements ServerRepository {
  _FakeServers(this.server);

  final MusicServer server;

  @override
  Future<Result<MusicServer?>> getServerById(String serverId) async =>
      ResultHelper.success(server);
}
