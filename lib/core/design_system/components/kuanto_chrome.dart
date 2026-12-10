import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/components/kuanto_buttons.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// AppBar limpo do Kuanto 3.0.
class KuantoAppBar extends StatelessWidget implements PreferredSizeWidget {
  const KuantoAppBar({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.actions,
    this.centerTitle = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final bool centerTitle;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return AppBar(
      centerTitle: centerTitle,
      leading: leading,
      actions: actions,
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      title: subtitle == null
          ? Text(
              title,
              style: k.typography.h3.copyWith(color: c.textPrimary),
            )
          : Column(
              crossAxisAlignment: centerTitle
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: k.typography.h3.copyWith(color: c.textPrimary),
                ),
                Text(
                  subtitle!,
                  style: k.typography.caption.copyWith(color: c.textSecondary),
                ),
              ],
            ),
    );
  }
}

/// Cabeçalho de seção com ação opcional ("Ver tudo").
class KuantoSectionHeader extends StatelessWidget {
  const KuantoSectionHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: k.typography.h3.copyWith(
                  fontSize: 17,
                  color: c.textPrimary,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: k.typography.bodySm.copyWith(color: c.textSecondary),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (actionLabel != null && onAction != null)
          KuantoGhostButton(label: actionLabel!, onPressed: onAction),
      ],
    );
  }
}

/// Badge discreto (ponto ou contador numérico) do Kuanto 3.0.
class KuantoBadge extends StatelessWidget {
  const KuantoBadge({
    super.key,
    this.count,
    this.color,
    this.visible = true,
  });

  final int? count;
  final Color? color;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible || (count != null && count! <= 0)) {
      return const SizedBox.shrink();
    }

    final k = context.kuanto;
    final c = k.colors;
    final bg = color ?? c.expense;

    if (count == null) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      );
    }

    final text = count! > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: k.radius.fullBorder,
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: k.typography.caption.copyWith(
          color: k.isDark ? const Color(0xFF0B1A2B) : Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 10,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Avatar circular (iniciais individuais ou par do casal).
class KuantoAvatar extends StatelessWidget {
  const KuantoAvatar({
    required this.initials,
    super.key,
    this.size = 36,
    this.backgroundColor,
    this.foregroundColor,
    this.partnerInitials,
  });

  final String initials;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final String? partnerInitials;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    Widget buildCircle(String text, Color bg, Color fg) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: c.surface1, width: 2),
        ),
        alignment: Alignment.center,
        child: Text(
          text.toUpperCase(),
          style: k.typography.labelMd.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
            fontSize: size * 0.36,
          ),
        ),
      );
    }

    final primaryCircle = buildCircle(
      initials,
      backgroundColor ?? c.brandPrimaryContainer,
      foregroundColor ?? c.brandPrimaryOnContainer,
    );

    if (partnerInitials == null || partnerInitials!.isEmpty) {
      return primaryCircle;
    }

    return SizedBox(
      width: size * 1.65,
      height: size,
      child: Stack(
        children: [
          primaryCircle,
          Positioned(
            left: size * 0.65,
            child: buildCircle(
              partnerInitials!,
              c.coupleContainer,
              c.coupleAccent,
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper para exibir bottom sheets padronizados do Kuanto 3.0.
abstract final class KuantoModalSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    String? title,
    String? subtitle,
    bool isScrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true,
      builder: (sheetCtx) {
        final k = sheetCtx.kuanto;
        final c = k.colors;
        return Padding(
          padding: EdgeInsets.only(
            left: k.spacing.xl,
            right: k.spacing.xl,
            bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom + k.spacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Text(
                  title,
                  style: k.typography.h3.copyWith(color: c.textPrimary),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: k.spacing.xs),
                  Text(
                    subtitle,
                    style: k.typography.bodyMd.copyWith(color: c.textSecondary),
                  ),
                ],
                SizedBox(height: k.spacing.lg),
              ],
              builder(sheetCtx),
            ],
          ),
        );
      },
    );
  }
}

/// Helper para diálogos de confirmação acessíveis do Kuanto 3.0.
abstract final class KuantoDialog {
  static Future<bool> confirm({
    required BuildContext context,
    required String title,
    required String message,
    String confirmLabel = 'Confirmar',
    String cancelLabel = 'Cancelar',
    bool isDanger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final k = dialogCtx.kuanto;
        final c = k.colors;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actionsPadding: EdgeInsets.fromLTRB(
            k.spacing.lg,
            0,
            k.spacing.lg,
            k.spacing.lg,
          ),
          actions: [
            KuantoGhostButton(
              label: cancelLabel,
              color: c.textSecondary,
              onPressed: () => Navigator.of(dialogCtx).pop(false),
            ),
            SizedBox(width: k.spacing.sm),
            KuantoPrimaryButton(
              label: confirmLabel,
              expand: false,
              variant: isDanger
                  ? KuantoButtonVariant.danger
                  : KuantoButtonVariant.filled,
              onPressed: () => Navigator.of(dialogCtx).pop(true),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}
