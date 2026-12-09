import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/tags/models/tag_models.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';
import 'package:kuanto_app/features/transactions/utils/reminder_schedule.dart';

class TransactionTile extends StatelessWidget {
  final Transaction transaction;
  final TagModel? tag;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool isPrivate;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.tag,
    this.onTap,
    this.onDelete,
    this.isPrivate = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final isExpense = transaction.isExpense;
    final color = isExpense ? c.expense : c.income;
    final sign = isExpense ? '-' : '+';
    final tagModel = tag;

    final hasReceipt =
        transaction.receiptId != null && transaction.receiptId!.isNotEmpty;

    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(
        horizontal: k.spacing.lg,
        vertical: k.spacing.xs,
      ),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withAlpha(k.isDark ? 36 : 26),
          borderRadius: k.radius.mdBorder,
        ),
        child: Icon(
          hasReceipt
              ? Icons.receipt_long_rounded
              : (isExpense
                  ? Icons.north_east_rounded
                  : Icons.south_west_rounded),
          size: 20,
          color: color,
        ),
      ),
      title: Text(
        transaction.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: k.typography.labelLg.copyWith(
          color: c.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _subtitle(),
            style: k.typography.bodySm.copyWith(color: c.textSecondary),
          ),
          if (tagModel != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Color(tagModel.color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      tagModel.name,
                      style: k.typography.caption.copyWith(
                        color: Color(tagModel.color),
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          if (hasReceipt)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.qr_code_rounded, size: 12, color: c.brandPrimary),
                  const SizedBox(width: 4),
                  Text(
                    'Cupom fiscal • Ver itens',
                    style: k.typography.caption.copyWith(
                      color: c.brandPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (transaction.isExpense && transaction.reminderEnabled)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 13,
                    color: c.warning,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      ReminderSchedule.summarize(
                        TransactionReminderService.instance.leadDays,
                      ),
                      style: k.typography.caption.copyWith(color: c.warning),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isPrivate
                ? 'R\$ •••••'
                : '$sign ${CurrencyFormatter.format(transaction.amount)}',
            style: k.typography.moneyRow.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          if (onDelete != null)
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: c.textTertiary),
              onPressed: onDelete,
              tooltip: 'Excluir',
            ),
        ],
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      DateFormatter.formatDayMonthYear(transaction.date),
      if (transaction.partnerSynced) 'Parceiro',
      if (transaction.paymentMethod.isNotEmpty) transaction.paymentMethod,
      if (transaction.isInstallment && transaction.totalInstallments > 1)
        '${transaction.installmentNumber}/${transaction.totalInstallments}',
    ];
    return parts.join(' • ');
  }
}
