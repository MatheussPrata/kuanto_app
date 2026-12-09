import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Skeleton animado (shimmer 1.2s) do Kuanto 3.0.
///
/// Substitui `Deferred(700ms)` e spinners crus por placeholders reativos
/// que preservam o layout sem saltos visuais.
class KuantoSkeleton extends StatefulWidget {
  const KuantoSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius,
    this.isCircle = false,
  });

  const KuantoSkeleton.line({
    super.key,
    this.width = double.infinity,
    this.height = 14,
  })  : borderRadius = null,
        isCircle = false;

  const KuantoSkeleton.circle({
    required double size,
    super.key,
  })  : width = size,
        height = size,
        borderRadius = null,
        isCircle = true;

  const KuantoSkeleton.card({
    super.key,
    this.width = double.infinity,
    this.height = 112,
    this.borderRadius,
  }) : isCircle = false;

  final double? width;
  final double height;
  final BorderRadius? borderRadius;
  final bool isCircle;

  @override
  State<KuantoSkeleton> createState() => _KuantoSkeletonState();
}

class _KuantoSkeletonState extends State<KuantoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final baseColor = k.isDark ? k.colors.surface2 : k.colors.surface3;
    final highlightColor = k.isDark ? k.colors.surface3 : k.colors.surface2;
    final radius = widget.isCircle
        ? k.radius.fullBorder
        : (widget.borderRadius ?? k.radius.smBorder);

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final slide = (_controller.value * 2) - 0.5;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment(slide - 0.6, 0),
                end: Alignment(slide + 0.6, 0),
                colors: [baseColor, highlightColor, baseColor],
              ),
            ),
          );
        },
      ),
    );
  }
}
