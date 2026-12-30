import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/design_system/design_system.dart';
import 'package:omnisonic/core/entities/entities.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/offline_repository.dart';
import 'package:omnisonic/core/services/offline_mode_service.dart';
import 'package:omnisonic/features/offline/domain/services/offline_content_filter.dart';
import 'package:omnisonic/features/offline/domain/usecases/manage_offline_mode_use_case.dart';
import 'package:omnisonic/features/offline/presentation/pages/offline_mode_page.dart';
import 'package:omnisonic/features/offline/presentation/viewmodels/offline_mode_view_model.dart';
import 'package:omnisonic/features/ui/presentation/widgets/widgets.dart';
import 'package:provider/provider.dart';

import '../../helpers/entity_factories.dart';
import '../../helpers/widget_harness.dart';

/// #143: every change to the downloads replaced the page with a skeleton.
void main() {
  late _FakeUseCase useCase;
  late OfflineModeViewModel viewModel;

  setUp(() {
    useCase = _FakeUseCase();
    viewModel = OfflineModeViewModel(
      offlineModeService: _FakeOfflineModeService(),
      manageOfflineModeUseCase: useCase,
      offlineRepository: _FakeOfflineRepository(),
    );
  });

  tearDown(() => viewModel.dispose());

  test('a refresh asked for during a load is not lost', () async {
    useCase.gate = Completer<void>();
    final first = viewModel.refreshOfflineCollection();
    useCase.tracks = [testTrack()];
    await viewModel.refreshOfflineCollection();

    useCase.gate!.complete();
    await first;
    await pumpEventQueue();

    expect(viewModel.offlineTracks, hasLength(1));
    expect(viewModel.isLoading, isFalse);
  });

  test('storage details leave the page state alone', () async {
    await pumpEventQueue();
    final states = <(bool, String?)>[];
    viewModel.addListener(
      () => states.add((viewModel.isLoading, viewModel.errorMessage)),
    );

    expect(await viewModel.getOfflineStats(), isNull);
    expect(states, isEmpty);
  });

  testWidgets('the downloads stay on screen while they reload', (tester) async {
    useCase.tracks = [testTrack()];
    final models = TestViewModels();
    await pumpPage(
      tester,
      MultiProvider(
        providers: [
          ...models.providers,
          ChangeNotifierProvider.value(value: viewModel),
        ],
        child: const OfflineModePage(),
      ),
      viewModels: models,
    );
    await viewModel.refreshOfflineCollection();
    await tester.pumpAndSettle();
    expect(find.byType(TrackRow), findsOneWidget);

    useCase
      ..gate = Completer<void>()
      ..fail = true;
    unawaited(viewModel.refreshOfflineCollection());
    await tester.pump();
    expect(viewModel.isLoading, isTrue);
    expect(find.byType(TrackRow), findsOneWidget);

    // A failed reload is a banner over what was there.
    useCase.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(InlineBanner), findsOneWidget);
    expect(find.byType(TrackRow), findsOneWidget);

    await tester.tap(find.byIcon(OmnisonicIcons.analytics));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load the storage details"), findsOneWidget);
  });
}

class _FakeUseCase extends Fake implements ManageOfflineModeUseCase {
  List<Track> tracks = [];
  Completer<void>? gate;
  bool fail = false;

  @override
  Future<Result<dynamic>> call(OfflineModeParams params) async {
    if (params.action != OfflineModeAction.getOfflineCollection) {
      return ResultHelper.failure(const CacheFailure('no stats'));
    }
    final read = tracks;
    if (gate != null) await gate!.future;
    if (fail) return ResultHelper.failure(const CacheFailure('no cache'));
    return ResultHelper.success(
      OfflineCollectionResult(
        tracks: read,
        albums: const [],
        artists: const [],
        playlists: const [],
        stats: const OfflineCacheStats(
          totalTracks: 1,
          cachedTracks: 1,
          totalAlbums: 0,
          cachedAlbums: 0,
          totalArtists: 0,
          cachedArtists: 0,
        ),
      ),
    );
  }
}

class _FakeOfflineModeService extends Fake implements OfflineModeService {
  @override
  Stream<bool> get offlineModeStream => const Stream.empty();
  @override
  Stream<ConnectivityResult> get connectivityStream => const Stream.empty();
}

class _FakeOfflineRepository extends Fake implements OfflineRepository {
  @override
  bool isTrackDownloading(String trackId) => false;
}
