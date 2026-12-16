import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/transactions/utils/card_transaction_grouper.dart';

class CardGroupTile extends StatelessWidget {
  final CardGroupEntry entry;
  final VoidCallback? onTap;
  final bool isPrivate;

  const CardGroupTile({
    super.key,
    required this.entry,
    this.onTap,
    this.isPrivate = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final baseColor = entry.cardColor;
    final hsl = HSLColor.fromColor(baseColor);
    final lighterColor =
        hsl.withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0)).toColor();
    final darkerColor =
        hsl.withLightness((hsl.lightness - 0.15).clamp(0.0, 1.0)).toColor();
    final onCardColor =
        baseColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final amountColor = entry.isExpense ? c.expense : c.income;
    final lastFourDigits = entry.lastFourDigits;

    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(
        horizontal: k.spacing.lg,
        vertical: k.spacing.xs,
      ),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: baseColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: k.radius.mdBorder,
              gradient: LinearGradient(
                colors: [lighterColor, darkerColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Icon(
              Icons.credit_card_rounded,
              size: 20,
              color: onCardColor,
            ),
          ),
        ],
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              entry.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: k.typography.labelLg.copyWith(
                color: c.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (lastFourDigits != null)
            Text(
              ' •••• $lastFourDigits',
              style: k.typography.bodySm.copyWith(color: c.textTertiary),
            ),
        ],
      ),
      subtitle: Text(
        '${DateFormatter.formatDayMonthYear(entry.latestDate)} • '
        '${entry.count == 1 ? '1 compra' : '${entry.count} compras'} • '
        'Ver extrato',
        style: k.typography.bodySm.copyWith(color: c.textSecondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isPrivate
                ? r'R$ •••••'
                : '${entry.isExpense ? '-' : '+'} '
                    '${CurrencyFormatter.format(entry.displayAmount)}',
            style: k.typography.moneyRow.copyWith(
              fontWeight: FontWeight.w600,
              color: amountColor,
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: c.textTertiary),
        ],
      ),
    );
  }
}
