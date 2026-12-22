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
      home: SizedBox(width: 300, height: 300, child: child),
    );

void main() {
  testWidgets('draws the three Aurora blobs', (t) async {
    await t.pumpWidget(_host(const AuroraMesh()));
    expect(
      find.descendant(
        of: find.byType(AuroraMesh),
        matching: find.byType(DecoratedBox),
      ),
      findsNWidgets(3),
    );
  });

  testWidgets('opacity scales the blob alpha', (t) async {
    await t.pumpWidget(_host(const AuroraMesh(opacity: 0.5)));
    final box = t
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(AuroraMesh),
            matching: find.byType(DecoratedBox),
          ),
        )
        .first;
    final colors =
        ((box.decoration as BoxDecoration).gradient as RadialGradient).colors;
    expect(
      colors.first.a,
      closeTo(OmnisonicBrand.dark.auroraMesh.first.colors.first.a * 0.5, 0.01),
    );
  });

  testWidgets('never asks for another frame', (t) async {
    await t.pumpWidget(_host(const AuroraMesh()));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('ignores pointers and semantics', (t) async {
    await t.pumpWidget(_host(const AuroraMesh()));
    expect(
      find.descendant(
        of: find.byType(AuroraMesh),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(AuroraMesh),
        matching: find.byType(ExcludeSemantics),
      ),
      findsWidgets,
    );
  });
}
