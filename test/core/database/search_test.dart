import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/database/app_database.dart';

import '../../helpers/entity_factories.dart';

void main() {
  late AppDatabase database;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    await database.serverDao.insertServer(testServer(), '');
    await database.musicDao.insertTracks([
      for (final (i, title) in [
        'Группа крови',
        'Élan',
        '100% Pure Love',
        '1000 Miles',
        'snake_case',
        'snakeXcase',
        'What? [Live]',
      ].indexed)
        testTrack(id: 'server1_$i', title: title, artist: 'A', album: 'B'),
    ]);
  });

  tearDown(() => database.close());

  Future<List<String>> search(String query) async => [
    for (final t in await database.musicDao.searchTracks(query)) t.title,
  ];

  test('ignores case outside ASCII too', () async {
    expect(await search('группа'), ['Группа крови']);
    expect(await search('ГРУППА КРОВИ'), ['Группа крови']);
    expect(await search('élan'), ['Élan']);
    expect(await search('PURE love'), ['100% Pure Love']);
  });

  test('wildcard characters are searched for literally', () async {
    expect(await search('100%'), ['100% Pure Love']);
    expect(await search('e_c'), ['snake_case']);
    expect(await search('?'), ['What? [Live]']);
    expect(await search('[live]'), ['What? [Live]']);
    expect(await search('*'), isEmpty);
  });
}
