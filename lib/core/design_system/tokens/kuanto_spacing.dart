import 'package:flutter/material.dart';

/// Tokens de espaçamento (grid base 4pt) do Kuanto 3.0.
@immutable
class KuantoSpacing {
  const KuantoSpacing({
    this.xs = 4,
    this.sm = 8,
    this.md = 12,
    this.lg = 16,
    this.xl = 20,
    this.xxl = 24,
    this.section = 40,
  });

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;
  final double section;

  EdgeInsets get pageHorizontal => EdgeInsets.symmetric(horizontal: lg);
  EdgeInsets get cardPadding => EdgeInsets.all(lg);
}

/// Tokens de border-radius do Kuanto 3.0.
@immutable
class KuantoRadius {
  const KuantoRadius({
    this.sm = 8,
    this.md = 12,
    this.lg = 16,
    this.xl = 20,
    this.full = 9999,
  });

  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double full;

  BorderRadius get smBorder => BorderRadius.circular(sm);
  BorderRadius get mdBorder => BorderRadius.circular(md);
  BorderRadius get lgBorder => BorderRadius.circular(lg);
  BorderRadius get xlBorder => BorderRadius.circular(xl);
  BorderRadius get fullBorder => BorderRadius.circular(full);
}

/// Tokens de elevação (sombras suaves, sem preto puro) do Kuanto 3.0.
@immutable
class KuantoElevation {
  const KuantoElevation({
    required this.level0,
    required this.level1,
    required this.level2,
    required this.level3,
  });

  factory KuantoElevation.light() {
    return const KuantoElevation(
      level0: [],
      level1: [
        BoxShadow(
          color: Color(0x140F172A),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
      level2: [
        BoxShadow(
          color: Color(0x0F0F172A),
          blurRadius: 8,
          offset: Offset(0, 4),
        ),
      ],
      level3: [
        BoxShadow(
          color: Color(0x140F172A),
          blurRadius: 16,
          offset: Offset(0, 10),
        ),
      ],
    );
  }

  factory KuantoElevation.dark() {
    return const KuantoElevation(
      level0: [],
      level1: [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
      level2: [
        BoxShadow(
          color: Color(0x4D000000),
          blurRadius: 8,
          offset: Offset(0, 4),
        ),
      ],
      level3: [
        BoxShadow(
          color: Color(0x40000000),
          blurRadius: 16,
          offset: Offset(0, 10),
        ),
      ],
    );
  }

  final List<BoxShadow> level0;
  final List<BoxShadow> level1;
  final List<BoxShadow> level2;
  final List<BoxShadow> level3;

  static KuantoElevation lerp(
    KuantoElevation a,
    KuantoElevation b,
    double t,
  ) {
    return KuantoElevation(
      level0: BoxShadow.lerpList(a.level0, b.level0, t) ?? const [],
      level1: BoxShadow.lerpList(a.level1, b.level1, t) ?? const [],
      level2: BoxShadow.lerpList(a.level2, b.level2, t) ?? const [],
      level3: BoxShadow.lerpList(a.level3, b.level3, t) ?? const [],
    );
  }
}
