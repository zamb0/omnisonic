import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/design_system/design_system.dart';

Widget _host(Widget child, {bool reduce = false, ThemeData? theme}) =>
    MaterialApp(
      theme: theme ?? OmnisonicTheme.darkTheme,
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
        child: w!,
      ),
      home: SizedBox(width: 400, height: 600, child: child),
    );

void main() {
  testWidgets(
    'with no cover it is the Aurora mesh, not a flat canvas, and still',
    (t) async {
      await t.pumpWidget(_host(const ArtTintBackground()));
      expect(find.byType(AuroraMesh), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      expect(t.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('with a cover it follows the cover and has no mesh', (t) async {
    await t.pumpWidget(_host(const ArtTintBackground(seed: Color(0xFF3366CC))));
    expect(find.byType(AuroraMesh), findsNothing);
  });

  for (final light in [false, true]) {
    testWidgets('the fallback is painted on ${light ? 'light' : 'dark'} too', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          const ArtTintBackground(),
          theme: light ? OmnisonicTheme.lightTheme : OmnisonicTheme.darkTheme,
        ),
      );
      expect(find.byType(AuroraMesh), findsOneWidget);
    });
  }

  testWidgets('it never takes pointers', (t) async {
    var taps = 0;
    await t.pumpWidget(
      _host(
        ArtTintBackground(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await t.tapAt(const Offset(200, 300));
    expect(taps, 1);
  });
}
