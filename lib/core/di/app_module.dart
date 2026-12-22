import 'package:injectable/injectable.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../database/app_database.dart';
import '../database/daos/cache_dao.dart';
import '../database/data_sources/local_music_data_source.dart';
import '../database/data_sources/local_server_data_source.dart';
import '../database/data_sources/local_playlist_data_source.dart';
import '../database/data_sources/offline_local_data_source.dart';
import '../services/subsonic_api_client.dart';
import '../services/server_connection_service.dart';
import '../services/server_status_monitor.dart';
import '../services/deduplication_engine.dart';
import '../services/source_selection_service.dart';
import '../services/cache_manager.dart';
import '../services/download_manager.dart';
import '../services/offline_mode_service.dart';
import '../utils/server_validator.dart';
import '../repositories/music_repository.dart';
import '../repositories/server_repository.dart';
import '../repositories/playback_repository.dart';
import '../repositories/lyrics_repository.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/offline_repository.dart';
import '../../features/music/data/repositories/music_repository_impl.dart';
import '../../features/servers/data/repositories/server_repository_impl.dart';
import '../../features/playback/data/repositories/playback_repository_impl.dart';
import '../../features/playback/data/datasources/audio_player_data_source.dart';
import '../../features/playback/data/datasources/audio_service_handler.dart';
import '../../features/playback/data/datasources/media_library_browser.dart';
import '../usecases/play_track_use_case.dart';
import '../../features/playback/data/datasources/audio_focus_manager.dart';
import '../../features/playback/data/datasources/adaptive_streaming_service.dart';
import '../../features/playback/data/datasources/mpris_handler.dart';
import '../../features/playback/data/datasources/playback_service.dart';
import '../../features/lyrics/data/datasources/lyrics_cache_data_source.dart';
import '../../features/lyrics/data/datasources/lyrics_remote_data_source.dart';
import '../../features/lyrics/data/repositories/lyrics_repository_impl.dart';
import '../../features/offline/data/repositories/offline_repository_impl.dart';
import '../../features/offline/domain/services/offline_content_filter.dart';
import '../../features/offline/domain/usecases/manage_offline_mode_use_case.dart';

// ViewModels

// BLoCs

@module
abstract class AppModule {
  // External dependencies
  @lazySingleton
  Dio get dio => Dio();

  @lazySingleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage();

  // Database
  @lazySingleton
  AppDatabase get database => AppDatabase();

  // Data sources
  @lazySingleton
  LocalMusicDataSource localMusicDataSource(AppDatabase database) =>
      LocalMusicDataSource(database);

  @lazySingleton
  LocalServerDataSource localServerDataSource(AppDatabase database) =>
      LocalServerDataSource(database);

  @lazySingleton
  LocalPlaylistDataSource localPlaylistDataSource(AppDatabase database) =>
      LocalPlaylistDataSource(database);

  @lazySingleton
  LyricsRemoteDataSource lyricsRemoteDataSource(Dio dio) =>
      LyricsRemoteDataSource(dio: dio);

  @lazySingleton
  LyricsCacheDataSource lyricsCacheDataSource() => LyricsCacheDataSource();

  // Services
  @lazySingleton
  SubsonicApiClient subsonicApiClient(Dio dio) => SubsonicApiClient(dio: dio);

  @lazySingleton
  ServerConnectionService serverConnectionService(
    SubsonicApiClient apiClient,
    FlutterSecureStorage secureStorage,
    AppDatabase database,
  ) => ServerConnectionService(
    apiClient: apiClient,
    secureStorage: secureStorage,
    database: database,
  );

  @lazySingleton
  ServerStatusMonitor serverStatusMonitor(
    ServerConnectionService connectionService,
  ) => ServerStatusMonitor(connectionService: connectionService);

  @lazySingleton
  ServerValidator serverValidator() => ServerValidator();

  @lazySingleton
  DeduplicationEngine deduplicationEngine() => DeduplicationEngine();

  @lazySingleton
  SourceSelectionService sourceSelectionService(
    ServerRepository serverRepository,
    OfflineRepository offlineRepository,
  ) => SourceSelectionService(
    serverRepository: serverRepository,
    offlineRepository: offlineRepository,
  );

  // Playback components
  @lazySingleton
  AdaptiveStreamingService adaptiveStreamingService() =>
      AdaptiveStreamingService();

  @lazySingleton
  AudioPlayerDataSource audioPlayerDataSource(
    AdaptiveStreamingService adaptiveStreamingService,
    OfflineRepository offlineRepository,
  ) => AudioPlayerDataSource(
    adaptiveStreamingService: adaptiveStreamingService,
    offlineRepository: offlineRepository,
  );

  @lazySingleton
  MediaLibraryBrowser mediaLibraryBrowser(
    MusicRepository musicRepository,
    PlaylistRepository playlistRepository,
    PlayTrackUseCase playTrackUseCase,
  ) => MediaLibraryBrowser(
    musicRepository: musicRepository,
    playlistRepository: playlistRepository,
    playTrackUseCase: playTrackUseCase,
  );

  @lazySingleton
  AudioServiceHandler audioServiceHandler(
    AudioPlayerDataSource audioPlayerDataSource,
    MediaLibraryBrowser mediaLibraryBrowser,
  ) => AudioServiceHandler(
    audioPlayerDataSource: audioPlayerDataSource,
    mediaLibraryBrowser: mediaLibraryBrowser,
  );

  @lazySingleton
  AudioFocusManager audioFocusManager(
    AudioPlayerDataSource audioPlayerDataSource,
  ) => AudioFocusManager(audioPlayerDataSource: audioPlayerDataSource);

  @lazySingleton
  MprisHandler mprisHandler(AudioPlayerDataSource audioPlayerDataSource) =>
      MprisHandler(audioPlayerDataSource: audioPlayerDataSource);

  @lazySingleton
  PlaybackService playbackService(
    AudioPlayerDataSource audioPlayerDataSource,
    AudioServiceHandler audioServiceHandler,
    AudioFocusManager audioFocusManager,
    MprisHandler mprisHandler,
  ) => PlaybackService(
    audioPlayerDataSource: audioPlayerDataSource,
    audioServiceHandler: audioServiceHandler,
    audioFocusManager: audioFocusManager,
    mprisHandler: mprisHandler,
  );

  // Repository implementations
  @LazySingleton(as: ServerRepository)
  ServerRepositoryImpl serverRepository(
    LocalServerDataSource localDataSource,
    ServerConnectionService connectionService,
    ServerStatusMonitor statusMonitor,
  ) => ServerRepositoryImpl(
    localDataSource: localDataSource,
    connectionService: connectionService,
    statusMonitor: statusMonitor,
  );

  @LazySingleton(as: MusicRepository)
  MusicRepositoryImpl musicRepository(
    LocalMusicDataSource localDataSource,
    SubsonicApiClient apiClient,
    ServerRepository serverRepository,
    ServerConnectionService connectionService,
    DeduplicationEngine deduplicationEngine,
    SourceSelectionService sourceSelectionService,
  ) => MusicRepositoryImpl(
    localDataSource: localDataSource,
    apiClient: apiClient,
    serverRepository: serverRepository,
    connectionService: connectionService,
    deduplicationEngine: deduplicationEngine,
    sourceSelectionService: sourceSelectionService,
  );

  @LazySingleton(as: PlaybackRepository)
  PlaybackRepositoryImpl playbackRepository(
    AudioPlayerDataSource audioPlayerDataSource,
  ) => PlaybackRepositoryImpl(audioPlayerDataSource: audioPlayerDataSource);

  @LazySingleton(as: LyricsRepository)
  LyricsRepositoryImpl lyricsRepository(
    LyricsRemoteDataSource remoteDataSource,
    LyricsCacheDataSource cacheDataSource,
  ) => LyricsRepositoryImpl(
    remoteDataSource: remoteDataSource,
    cacheDataSource: cacheDataSource,
  );

  // Offline / downloads
  @lazySingleton
  CacheDao cacheDao(AppDatabase database) => CacheDao(database);

  @lazySingleton
  OfflineLocalDataSource offlineLocalDataSource(CacheDao cacheDao) =>
      OfflineLocalDataSource(cacheDao: cacheDao);

  @lazySingleton
  CacheManager cacheManager() => CacheManager();

  @lazySingleton
  DownloadManager downloadManager(Dio dio) => DownloadManager(dio: dio);

  @lazySingleton
  OfflineModeService offlineModeService() => OfflineModeService();

  @LazySingleton(as: OfflineRepository)
  OfflineRepositoryImpl offlineRepository(
    DownloadManager downloadManager,
    CacheManager cacheManager,
    OfflineLocalDataSource localDataSource,
  ) => OfflineRepositoryImpl(
    downloadManager: downloadManager,
    cacheManager: cacheManager,
    localDataSource: localDataSource,
  );

  @lazySingleton
  OfflineContentFilter offlineContentFilter(
    OfflineRepository offlineRepository,
  ) => OfflineContentFilter(offlineRepository: offlineRepository);

  @lazySingleton
  ManageOfflineModeUseCase manageOfflineModeUseCase(
    OfflineModeService offlineModeService,
    MusicRepository musicRepository,
    PlaylistRepository playlistRepository,
    OfflineRepository offlineRepository,
    OfflineContentFilter contentFilter,
  ) => ManageOfflineModeUseCase(
    offlineModeService: offlineModeService,
    musicRepository: musicRepository,
    playlistRepository: playlistRepository,
    offlineRepository: offlineRepository,
    contentFilter: contentFilter,
  );
}
