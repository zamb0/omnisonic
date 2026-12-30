import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/errors/errors.dart';
import 'package:omnisonic/core/repositories/repositories.dart';
import 'package:omnisonic/core/usecases/usecases.dart';
import 'package:omnisonic/features/music/presentation/viewmodels/music_library_view_model.dart';

import '../../../helpers/entity_factories.dart';

/// #135: a refused star read as "the library failed to sync" on every page.
void main() {
  test('a refused star is an action error, not a library error', () async {
    final viewModel = MusicLibraryViewModel(
      _RefusingMusic(),
      _FakeSync(),
      _FakeSearch(),
    );
    addTearDown(viewModel.dispose);

    await viewModel.starAlbum(testAlbum());

    expect(viewModel.errorMessage, isNull);
    expect(viewModel.actionError, isNotNull);

    viewModel.clearActionError();
    expect(viewModel.actionError, isNull);
  });
}

class _FakeSync extends Fake implements SyncMusicCollectionUseCase {}

class _FakeSearch extends Fake implements SearchMusicUseCase {}

class _RefusingMusic implements MusicRepository {
  @override
  Stream<UnifiedCollection> observeCollection() => const Stream.empty();

  @override
  Future<Result<void>> starAlbum(String albumId) async =>
      ResultHelper.failure(NetworkFailure('down'));

  // The home lists the view model also loads are not under test.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
