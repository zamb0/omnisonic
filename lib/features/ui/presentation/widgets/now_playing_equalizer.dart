import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/design_system/design_system.dart';

/// Three bars that say "this is the track playing", in a track row, the
/// resume card and the mini player (docs/design-system.md §7, §9.5).
///
/// - [playing]: the bars loop out of phase, about 900 ms, in steps: every
///   frame redraws the whole window, its glass blurs included, so moving them
///   at the display's rate kept the GPU busy for as long as music played.
/// - paused, or reduce motion: the bars hold still at mid height.
///
/// Announced as "Now playing" so the state does not rely on colour or
/// motion; a parent that already says it can [excludeSemantics].
class NowPlayingEqualizer extends StatelessWidget {
  const NowPlayingEqualizer({
    super.key,
    required this.playing,
    this.color,
    this.excludeSemantics = false,
  });

  /// Bar count and geometry.
  static const int barCount = 3;
  static const double barWidth = 3;
  static const double barGap = 2;
  static const double minBarHeight = 4;
  static const double maxBarHeight = 14;

  final bool playing;

  /// Bar colour; defaults to the accent.
  final Color? color;

  final bool excludeSemantics;

  static final _beat = _Beat();
  static const _still = AlwaysStoppedAnimation<int?>(null);

  /// How tall bar [index] is at [beat], from 0 to 1; half when still.
  static double _level(int index, int? beat) {
    if (beat == null) return 0.5;
    final loop = AnimationManager.equalizerBarDuration(index) * 2;
    final turns =
        AnimationManager.equalizerStep.inMicroseconds *
            beat /
            loop.inMicroseconds +
        index / barCount;
    return 0.5 + 0.5 * math.sin(turns * 2 * math.pi);
  }

  @override
  Widget build(BuildContext context) {
    final barColor = color ?? Theme.of(context).colorScheme.primary;
    final moving =
        playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;

    // Its own layer: without the boundary each step repainted whatever holds
    // them — the mini player's whole glass pane, or the track list around a
    // live row.
    final bars = RepaintBoundary(
      child: SizedBox(
        width: barCount * barWidth + (barCount - 1) * barGap,
        height: maxBarHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < barCount; i++) ...[
              if (i > 0) const SizedBox(width: barGap),
              ValueListenableBuilder<int?>(
                valueListenable: moving ? _beat : _still,
                builder: (context, beat, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(OmnisonicRadius.xs / 4),
                  ),
                  child: SizedBox(
                    width: barWidth,
                    height:
                        minBarHeight +
                        _level(i, beat) * (maxBarHeight - minBarHeight),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (excludeSemantics) return ExcludeSemantics(child: bars);
    return Semantics(
      label: 'Now playing',
      child: ExcludeSemantics(child: bars),
    );
  }
}

/// The step every equalizer on screen moves on, so that several of them share
/// one redraw. Runs only while one is listening.
class _Beat extends ValueNotifier<int?> {
  _Beat() : super(0);

  Timer? _timer;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _timer ??= Timer(AnimationManager.equalizerStep, _next);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    _timer?.cancel();
    _timer = null;
    value = 0;
  }

  void _next() {
    value = value! + 1;
    // The next step waits for this one to be drawn: no frames, no steps, so
    // it stands still by itself while the app is in the background.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      // Listeners may have left and come back meanwhile, starting their own.
      _timer?.cancel();
      _timer = hasListeners
          ? Timer(AnimationManager.equalizerStep, _next)
          : null;
    });
  }
}
