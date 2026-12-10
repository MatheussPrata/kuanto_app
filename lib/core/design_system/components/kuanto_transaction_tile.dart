import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuanto_app/core/design_system/components/kuanto_money_text.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Item de lista de transação padronizado do Kuanto 3.0.
///
/// Exibe ícone vetorial da categoria em badge tonal, título, subtítulo/data,
/// valor tabular à direita (com suporte ao Modo Privacidade) e badge opcional
/// de transação compartilhada do casal.
class KuantoTransactionTile extends StatelessWidget {
  const KuantoTransactionTile({
    required this.title,
    required this.amount,
    super.key,
    this.subtitle,
    this.categoryIcon = Icons.receipt_long_rounded,
    this.categoryColor,
    this.isIncome = false,
    this.isCouple = false,
    this.isPrivate = false,
    this.trailingCaption,
    this.onTap,
    this.onLongPress,
  });

  final String title;
  final double amount;
  final String? subtitle;
  final IconData categoryIcon;
  final Color? categoryColor;
  final bool isIncome;
  final bool isCouple;
  final bool isPrivate;
  final String? trailingCaption;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final iconAccent =
        categoryColor ?? (isIncome ? c.income : c.brandPrimary);

    return Material(
      color: Colors.transparent,
      borderRadius: k.radius.mdBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        onLongPress: onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onLongPress!();
              },
        borderRadius: k.radius.mdBorder,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: k.spacing.md,
            vertical: k.spacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconAccent.withAlpha(k.isDark ? 36 : 26),
                  borderRadius: k.radius.mdBorder,
                ),
                child: Icon(categoryIcon, size: 20, color: iconAccent),
              ),
              SizedBox(width: k.spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: k.typography.labelLg.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isCouple) ...[
                          SizedBox(width: k.spacing.xs + 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.coupleContainer,
                              borderRadius: k.radius.fullBorder,
                            ),
                            child: Text(
                              'Casal',
                              style: k.typography.caption.copyWith(
                                color: c.coupleAccent,
                                fontWeight: FontWeight.w600,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      SizedBox(height: k.spacing.xs / 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: k.typography.bodySm.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: k.spacing.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  KuantoMoneyText(
                    amount: isIncome ? amount.abs() : -amount.abs(),
                    size: KuantoMoneySize.row,
                    tone: isIncome
                        ? KuantoMoneyTone.income
                        : KuantoMoneyTone.expense,
                    showSign: true,
                    isPrivate: isPrivate,
                  ),
                  if (trailingCaption != null &&
                      trailingCaption!.isNotEmpty) ...[
                    SizedBox(height: k.spacing.xs / 2),
                    Text(
                      trailingCaption!,
                      style: k.typography.caption.copyWith(
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
