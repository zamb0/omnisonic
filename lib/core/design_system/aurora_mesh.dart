import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'brand.dart';

/// Three soft Aurora blobs (violet, magenta, coral) as a background
/// (docs/design-system.md §2.4): Now Playing over the cover tint, and the
/// fallback for screens that have no artwork to tint them.
///
/// It does not move: a full-window animation redraws everything above it,
/// glass blurs included, on every frame, for as long as the screen is open.
/// Purely decorative: it ignores pointers and is excluded from semantics.
class AuroraMesh extends StatelessWidget {
  const AuroraMesh({
    super.key,
    this.opacity = 1,
    this.brand,
    this.vignette = false,
  });

  /// Scales the blobs' own alpha (35 % dark, 22 % light): 1 keeps the brand
  /// values, less fades them.
  final double opacity;

  /// Overrides the ambient [OmnisonicBrand], e.g. the dark one on a surface
  /// that is always dark.
  final OmnisonicBrand? brand;

  /// Fades the mesh to nothing toward its edges, so a mesh that fills a
  /// *part* of the screen reads as a glow and not as a rectangle.
  final bool vignette;

  /// How far each blob sits from its brand position, in alignment units.
  static const double _spread = 0.12;

  @override
  Widget build(BuildContext context) {
    final brand = this.brand ?? OmnisonicBrand.of(context);
    final blobs = Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, blob) in brand.auroraMesh.indexed) _blob(blob, i),
      ],
    );
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: vignette
              ? ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const RadialGradient(
                    colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                    stops: [0.35, 1],
                  ).createShader(bounds),
                  child: blobs,
                )
              : blobs,
        ),
      ),
    );
  }

  Widget _blob(RadialGradient blob, int index) {
    final angle = index * 2 * math.pi / 3;
    final base = blob.center as Alignment;
    final center = Alignment(
      base.x + math.cos(angle) * _spread,
      base.y + math.sin(angle) * _spread,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: blob.radius,
          colors: [
            for (final c in blob.colors) c.withValues(alpha: c.a * opacity),
          ],
        ),
      ),
    );
  }
}
