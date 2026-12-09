import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Variantes visuais do [KuantoCard].
enum KuantoCardVariant {
  /// Superfície elevada (`surface1`) com borda sutil e sombra `level1`.
  elevated,

  /// Superfície `surface1` plana com borda `borderStrong`.
  bordered,

  /// Superfície secundária (`surface2`) plana para seções internas.
  subtle,

  /// Card com destaque suave de `coupleAccent` para funcionalidades do casal.
  couple,
}

/// Card padronizado do Kuanto 3.0 com microinteração de press (`0.98` em 150ms)
/// quando interativo (`onTap != null`).
class KuantoCard extends StatefulWidget {
  const KuantoCard({
    required this.child,
    super.key,
    this.variant = KuantoCardVariant.elevated,
    this.padding,
    this.margin,
    this.borderRadius,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.enableHaptics = true,
  });

  final Widget child;
  final KuantoCardVariant variant;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final bool enableHaptics;

  @override
  State<KuantoCard> createState() => _KuantoCardState();
}

class _KuantoCardState extends State<KuantoCard> {
  bool _pressed = false;

  bool get _isInteractive => widget.onTap != null || widget.onLongPress != null;

  void _setPressed(bool value) {
    if (!_isInteractive || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final radius = widget.borderRadius ?? k.radius.lgBorder;
    final effectivePadding = widget.padding ?? k.spacing.cardPadding;

    final (Color bg, BorderSide border, List<BoxShadow> shadows) =
        switch (widget.variant) {
      KuantoCardVariant.elevated => (
          c.surface1,
          BorderSide(color: c.borderSubtle),
          k.elevation.level1,
        ),
      KuantoCardVariant.bordered => (
          c.surface1,
          BorderSide(color: c.borderStrong),
          k.elevation.level0,
        ),
      KuantoCardVariant.subtle => (
          c.surface2,
          BorderSide(color: c.borderSubtle),
          k.elevation.level0,
        ),
      KuantoCardVariant.couple => (
          c.surface1,
          BorderSide(color: c.coupleAccent.withAlpha(115)),
          k.elevation.level1,
        ),
    };

    Widget card = AnimatedScale(
      scale: _pressed ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      child: Container(
        margin: widget.margin,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.fromBorderSide(border),
          boxShadow: shadows,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: _isInteractive
              ? InkWell(
                  borderRadius: radius,
                  onTapDown: (_) => _setPressed(true),
                  onTapCancel: () => _setPressed(false),
                  onTapUp: (_) => _setPressed(false),
                  onTap: widget.onTap == null
                      ? null
                      : () {
                          if (widget.enableHaptics) {
                            HapticFeedback.selectionClick();
                          }
                          widget.onTap!();
                        },
                  onLongPress: widget.onLongPress == null
                      ? null
                      : () {
                          if (widget.enableHaptics) {
                            HapticFeedback.mediumImpact();
                          }
                          widget.onLongPress!();
                        },
                  child: Padding(
                    padding: effectivePadding,
                    child: widget.child,
                  ),
                )
              : Padding(
                  padding: effectivePadding,
                  child: widget.child,
                ),
        ),
      ),
    );

    if (widget.semanticLabel != null) {
      card = Semantics(
        label: widget.semanticLabel,
        button: _isInteractive,
        child: card,
      );
    }

    return card;
  }
}
