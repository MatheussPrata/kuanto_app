import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/components/kuanto_buttons.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Estado vazio educativo e padronizado do Kuanto 3.0.
class KuantoEmptyState extends StatelessWidget {
  const KuantoEmptyState({
    required this.icon,
    required this.title,
    super.key,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.accentColor,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final accent = accentColor ?? c.brandPrimary;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: k.spacing.xxl,
          vertical: compact ? k.spacing.xl : k.spacing.section,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 52 : 68,
              height: compact ? 52 : 68,
              decoration: BoxDecoration(
                color: accent.withAlpha(k.isDark ? 36 : 24),
                borderRadius: k.radius.xlBorder,
                border: Border.all(color: accent.withAlpha(64)),
              ),
              child: Icon(
                icon,
                size: compact ? 26 : 32,
                color: accent,
              ),
            ),
            SizedBox(height: k.spacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: (compact ? k.typography.labelLg : k.typography.h3)
                  .copyWith(
                color: c.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              SizedBox(height: k.spacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: k.typography.bodyMd.copyWith(color: c.textSecondary),
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              SizedBox(height: k.spacing.xl),
              KuantoPrimaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expand: false,
                variant: KuantoButtonVariant.tonal,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
