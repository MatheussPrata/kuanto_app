import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Variantes visuais do [KuantoPrimaryButton].
enum KuantoButtonVariant { filled, tonal, danger }

/// Botão principal do Kuanto 3.0 com microinteração de escala (`0.96`, 150ms),
/// haptic feedback e estado de loading acessível.
class KuantoPrimaryButton extends StatefulWidget {
  const KuantoPrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.variant = KuantoButtonVariant.filled,
    this.isLoading = false,
    this.expand = true,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final KuantoButtonVariant variant;
  final bool isLoading;
  final bool expand;
  final String? semanticLabel;

  @override
  State<KuantoPrimaryButton> createState() => _KuantoPrimaryButtonState();
}

class _KuantoPrimaryButtonState extends State<KuantoPrimaryButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.isLoading;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    final (Color bg, Color fg) = switch (widget.variant) {
      KuantoButtonVariant.filled => (c.brandPrimary, c.textOnBrand),
      KuantoButtonVariant.tonal => (
          c.brandPrimaryContainer,
          c.brandPrimaryOnContainer,
        ),
      KuantoButtonVariant.danger => (
          c.expense,
          k.isDark ? const Color(0xFF0B1A2B) : Colors.white,
        ),
    };

    final effectiveBg = _enabled ? bg : c.surface3;
    final effectiveFg = _enabled ? fg : c.textTertiary;

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel ?? widget.label,
      child: AnimatedScale(
        scale: _pressed && _enabled ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: SizedBox(
          width: widget.expand ? double.infinity : null,
          height: 50,
          child: Material(
            color: effectiveBg,
            borderRadius: k.radius.mdBorder,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
              onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
              onTapCancel:
                  _enabled ? () => setState(() => _pressed = false) : null,
              onTap: _enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed!();
                    }
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: k.spacing.xl),
                child: Row(
                  mainAxisSize:
                      widget.expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.isLoading)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor: AlwaysStoppedAnimation<Color>(effectiveFg),
                        ),
                      )
                    else ...[
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 18, color: effectiveFg),
                        SizedBox(width: k.spacing.sm),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          overflow: TextOverflow.ellipsis,
                          style: k.typography.labelLg.copyWith(
                            color: effectiveFg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão secundário com borda do Kuanto 3.0.
class KuantoOutlinedButton extends StatelessWidget {
  const KuantoOutlinedButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    final button = OutlinedButton(
      onPressed: onPressed == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!();
            },
      style: OutlinedButton.styleFrom(
        minimumSize: Size(expand ? double.infinity : 0, 50),
        side: BorderSide(
          color: onPressed != null ? c.borderStrong : c.borderSubtle,
        ),
        foregroundColor: onPressed != null ? c.textPrimary : c.textTertiary,
        shape: RoundedRectangleBorder(borderRadius: k.radius.mdBorder),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18),
            SizedBox(width: k.spacing.sm),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: k.typography.labelLg.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    return button;
  }
}

/// Botão ghost (texto limpo) para ações terciárias.
class KuantoGhostButton extends StatelessWidget {
  const KuantoGhostButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final fg = color ?? k.colors.brandPrimary;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: fg,
        padding: EdgeInsets.symmetric(
          horizontal: k.spacing.md,
          vertical: k.spacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: k.radius.smBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16),
            SizedBox(width: k.spacing.xs),
          ],
          Text(
            label,
            style: k.typography.labelLg.copyWith(
              color: onPressed != null ? fg : k.colors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Variantes de [KuantoIconButton].
enum KuantoIconButtonVariant { filled, tonal, outlined, ghost }

/// Botão de ícone padronizado com área mínima de toque acessível (44x44).
class KuantoIconButton extends StatelessWidget {
  const KuantoIconButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    super.key,
    this.variant = KuantoIconButtonVariant.tonal,
    this.size = 42,
    this.iconSize = 20,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final KuantoIconButtonVariant variant;
  final double size;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    final (Color bg, Color fg, BorderSide? border) = switch (variant) {
      KuantoIconButtonVariant.filled => (
          color ?? c.brandPrimary,
          c.textOnBrand,
          null,
        ),
      KuantoIconButtonVariant.tonal => (
          c.surface2,
          color ?? c.textPrimary,
          BorderSide(color: c.borderSubtle),
        ),
      KuantoIconButtonVariant.outlined => (
          Colors.transparent,
          color ?? c.textPrimary,
          BorderSide(color: c.borderStrong),
        ),
      KuantoIconButtonVariant.ghost => (
          Colors.transparent,
          color ?? c.textSecondary,
          null,
        ),
    };

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: k.radius.mdBorder,
            side: border ?? BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onPressed!();
                  },
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: iconSize,
                color: onPressed != null ? fg : c.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
