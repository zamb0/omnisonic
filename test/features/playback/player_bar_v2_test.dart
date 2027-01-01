import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnisonic/core/design_system/design_system.dart';
import 'package:omnisonic/features/playback/presentation/widgets/animated_now_playing_bar.dart';
import 'package:omnisonic/features/playback/presentation/widgets/transport_controls.dart';
import 'package:omnisonic/features/ui/presentation/pages/main_shell.dart';
import 'package:omnisonic/features/ui/presentation/widgets/cover_art.dart';

import '../../helpers/entity_factories.dart';
import '../../helpers/widget_harness.dart';

/// docs/design-system.md §9.6: the player bars wear the Aurora signature.
void main() {
  Future<TestViewModels> pumpBar(
    WidgetTester tester, {
    required Size size,
    Duration position = const Duration(seconds: 51),
    bool isPlaying = true,
    ShellMode? shell,
  }) async {
    final models = TestViewModels();
    final track = testTrack(duration: const Duration(minutes: 3, seconds: 24));
    models.playback.emitPlaying(
      track,
      position: position,
      isPlaying: isPlaying,
    );
    await pumpPage(
      tester,
      Builder(
        builder: (context) {
          final bar = Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedNowPlayingBar(onTap: () {}),
          );
          // Without a shell the bar picks its layout from the width.
          return shell == null ? bar : ShellLayout(mode: shell, child: bar);
        },
      ),
      viewModels: models,
      size: size,
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 400));
    return models;
  }

  group('mini player (phone)', () {
    testWidgets('has a 44 PlayDisc and a 2 px Aurora line on the bottom edge', (
      tester,
    ) async {
      await pumpBar(tester, size: TestSizes.phone);
      expect(tester.getSize(find.byType(PlayDisc)), const Size(44, 44));

      final line = find.byType(AuroraProgressLine);
      expect(line, findsOneWidget);
      expect(tester.getSize(line).height, 2);
      final bar = tester.getRect(find.byType(AnimatedNowPlayingBar));
      expect(
        tester.getRect(line).bottom,
        closeTo(bar.bottom, 1),
        reason: 'the progress sits on the bottom edge',
      );
      expect(
        tester.widget<AuroraProgressLine>(line).fraction,
        closeTo(51 / 204, 0.001),
      );
    });

    testWidgets('the glass carries the cover tint at 12 %', (tester) async {
      await pumpBar(tester, size: TestSizes.phone);
      final tints = tester.widgetList<ColoredBox>(
        find.descendant(
          of: find.byType(AnimatedNowPlayingBar),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(tints.any((b) => (b.color.a - 0.12).abs() < 0.01), isTrue);
    });

    testWidgets('the disc pauses and resumes', (tester) async {
      final models = await pumpBar(tester, size: TestSizes.phone);
      expect(find.byIcon(OmnisonicIcons.pause), findsOneWidget);
      await tester.tap(find.byType(PlayDisc));
      await tester.pump(const Duration(milliseconds: 400));
      expect(models.playback.isPlaying, isFalse);
      expect(find.byIcon(OmnisonicIcons.playArrow), findsWidgets);
    });
  });

  group('tablet bar', () {
    // An 11" iPad in portrait leaves the bar ~690 pt beside the rail. The
    // three-column bar squeezed in there lost Repeat to a scroll, put Play,
    // the actions and the track on three different lines and shrank the
    // scrubber to ~100 pt.
    Future<void> pumpTablet(WidgetTester tester) => pumpBar(
      tester,
      size: const Size(690, 1100),
      shell: ShellMode.collapsedSidebar,
    );

    testWidgets('is one row: Play on the bar centre, everything on its line', (
      tester,
    ) async {
      await pumpTablet(tester);
      final bar = tester.getRect(find.byType(AnimatedNowPlayingBar));
      final play = tester.getRect(find.byType(PlayDisc));
      expect(play.size, const Size(48, 48));
      expect(play.center.dx, closeTo(bar.center.dx, 1));

      final line = play.center.dy;
      for (final finder in [
        find.byType(SkipPreviousButton),
        find.byType(SkipNextButton),
        find.byTooltip('Lyrics'),
        find.byTooltip('Queue'),
        find.byTooltip('Expand player'),
        find.byType(CoverArt),
      ]) {
        expect(tester.getRect(finder).center.dy, closeTo(line, 1));
        expect(bar.contains(tester.getRect(finder).bottomRight), isTrue);
      }
    });

    testWidgets('progress is the 2 px Aurora line, as on the phone', (
      tester,
    ) async {
      await pumpTablet(tester);
      expect(find.byType(AuroraProgressLine), findsOneWidget);
      expect(find.byType(AuroraProgress), findsNothing);
      final bar = tester.getRect(find.byType(AnimatedNowPlayingBar));
      expect(
        tester.getRect(find.byType(AuroraProgressLine)).bottom,
        closeTo(bar.bottom, 1),
      );
    });
  });

  group('transport bar (desktop)', () {
    testWidgets('Play on the bar centre; side controls on the transport line', (
      tester,
    ) async {
      await pumpBar(tester, size: TestSizes.desktop);
      final bar = tester.getRect(find.byType(AnimatedNowPlayingBar));
      final play = tester.getRect(find.byType(PlayDisc));
      expect(play.center.dx, closeTo(bar.center.dx, 1));
      for (final finder in [
        find.byType(ShuffleModeButton),
        find.byType(RepeatModeButton),
        find.byTooltip('Expand player'),
        find.byTooltip('Mute'),
      ]) {
        expect(tester.getRect(finder).center.dy, closeTo(play.center.dy, 1));
      }
      // The scrubber spans the column, at least as wide as the transport.
      final transport =
          tester.getRect(find.byType(RepeatModeButton)).right -
          tester.getRect(find.byType(ShuffleModeButton)).left;
      expect(
        tester.getRect(find.byType(AuroraProgress)).width,
        greaterThanOrEqualTo(transport),
      );
    });

    testWidgets('as much glass above the disc as under the seek line', (
      tester,
    ) async {
      await pumpBar(tester, size: TestSizes.desktop);
      final bar = tester.getRect(find.byType(AnimatedNowPlayingBar));
      final play = tester.getRect(find.byType(PlayDisc));
      // The visible line is centred in the scrubber's taller hit area.
      final seek = tester.getRect(find.byType(AuroraProgress));
      final lineBottom = seek.center.dy + AuroraProgress.trackHeight / 2;
      // Centred by its box, the column left the disc 4 px under the top
      // edge and ~18 px of empty glass under the line.
      expect(play.top - bar.top, closeTo(bar.bottom - lineBottom, 1));
      expect(play.top - bar.top, greaterThanOrEqualTo(12));
    });

    testWidgets('the volume slider is an even grey line, not an ink pill', (
      tester,
    ) async {
      await pumpBar(tester, size: const Size(2000, 900));
      final theme = SliderTheme.of(tester.element(find.byType(Slider)));
      final scheme = Theme.of(tester.element(find.byType(Slider))).colorScheme;
      expect(theme.activeTrackColor, scheme.onSurfaceVariant);
      expect(theme.trackHeight, AuroraProgress.trackHeight);
      // Material draws the fill 2 px taller than the rest by default.
      final heights = <double>[];
      expect(
        tester.renderObject(find.byType(Slider)),
        paints..everything((method, args) {
          if (method == #drawRRect) heights.add((args[0] as RRect).height);
          if (method == #drawDRRect) heights.add((args[0] as RRect).height);
          return true;
        }),
      );
      expect(heights, isNotEmpty);
      expect(heights.toSet(), {AuroraProgress.trackHeight});
    });

    testWidgets('has a 48 PlayDisc and the Aurora seek bar', (tester) async {
      await pumpBar(tester, size: TestSizes.desktop);
      expect(tester.getSize(find.byType(PlayDisc)), const Size(48, 48));
      expect(find.byType(AuroraProgress), findsOneWidget);
      expect(find.byType(AuroraProgressLine), findsNothing);
    });

    testWidgets('dragging the seek bar changes the label live and seeks once', (
      tester,
    ) async {
      final models = await pumpBar(tester, size: TestSizes.desktop);
      final rect = tester.getRect(find.byType(AuroraProgress));
      final gesture = await tester.startGesture(
        Offset(rect.left + 2, rect.center.dy),
      );
      await gesture.moveTo(
        Offset(rect.left + rect.width * 0.5, rect.center.dy),
      );
      await tester.pump();
      expect(
        find.text('1:42'),
        findsOneWidget,
        reason: 'elapsed follows the finger',
      );
      expect(
        models.playback.playbackState.position,
        const Duration(seconds: 51),
      );
      await gesture.up();
      await tester.pump();
      expect(models.playback.playbackState.position.inSeconds, closeTo(102, 4));
    });
  });

  testWidgets('PlayPauseButton: 64 when prominent, 48 by default', (
    tester,
  ) async {
    final models = TestViewModels();
    models.playback.emitPlaying(testTrack());
    await pumpPage(
      tester,
      Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PlayPauseButton(playback: models.playback),
            PlayPauseButton(playback: models.playback, prominent: true),
          ],
        ),
      ),
      viewModels: models,
      settle: false,
    );
    final sizes = tester
        .widgetList<PlayDisc>(find.byType(PlayDisc))
        .map((d) => d.size.diameter);
    expect(sizes, [48, 64]);
  });

  testWidgets('unmuting after dragging to zero restores the level', (
    tester,
  ) async {
    // #138: only the icon saved the level, so this jumped to 100 %.
    final models = await pumpBar(tester, size: const Size(1800, 900));
    await models.playback.setVolume(0.4);
    await tester.pump();

    await tester.drag(find.byType(Slider), const Offset(-80, 0));
    await tester.pump();
    expect(models.playback.volume, 0);

    await tester.tap(find.byTooltip('Unmute'));
    expect(models.playback.volume, 0.4);
  });
}
