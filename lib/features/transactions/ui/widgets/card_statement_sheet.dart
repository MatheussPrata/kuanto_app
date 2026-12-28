import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/tags/models/tag_models.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/transaction_tile.dart';
import 'package:kuanto_app/features/transactions/utils/card_transaction_grouper.dart';

Future<void> showCardStatementSheet(
  BuildContext context, {
  required CardGroupEntry initialEntry,
  required List<Transaction> Function(WidgetRef ref) transactionsSelector,
  Map<String, TagModel> tagsById = const {},
  bool isPrivate = false,
  required void Function(Transaction transaction) onTapTransaction,
  required Future<void> Function(Transaction transaction) onDeleteTransaction,
  VoidCallback? onOpenCardDetail,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (context, scrollController) {
          return _CardStatementSheetBody(
            initialEntry: initialEntry,
            transactionsSelector: transactionsSelector,
            tagsById: tagsById,
            isPrivate: isPrivate,
            onTapTransaction: onTapTransaction,
            onDeleteTransaction: onDeleteTransaction,
            onOpenCardDetail: onOpenCardDetail,
            scrollController: scrollController,
          );
        },
      );
    },
  );
}

class _CardStatementSheetBody extends ConsumerWidget {
  const _CardStatementSheetBody({
    required this.initialEntry,
    required this.transactionsSelector,
    required this.tagsById,
    required this.isPrivate,
    required this.onTapTransaction,
    required this.onDeleteTransaction,
    required this.onOpenCardDetail,
    required this.scrollController,
  });

  final CardGroupEntry initialEntry;
  final List<Transaction> Function(WidgetRef ref) transactionsSelector;
  final Map<String, TagModel> tagsById;
  final bool isPrivate;
  final void Function(Transaction transaction) onTapTransaction;
  final Future<void> Function(Transaction transaction) onDeleteTransaction;
  final VoidCallback? onOpenCardDetail;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = context.kuanto;
    final c = k.colors;
    final transactions = transactionsSelector(ref);
    final cards =
        ref.watch(creditCardsProvider).valueOrNull ?? const <CreditCardItem>[];
    final cardsById = <String, CreditCardItem>{
      for (final card in cards) card.id: card,
    };
    final entries =
        CardTransactionGrouper.group(transactions, cardsById: cardsById);

    CardGroupEntry? entry;
    for (final item in entries) {
      if (item is CardGroupEntry && item.groupKey == initialEntry.groupKey) {
        entry = item;
        break;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(k.radius.xl)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _DragHandle(color: c.borderStrong),
          if (entry == null)
            Expanded(child: _buildEmptyState(context))
          else ...[
            _buildHeader(context, entry),
            SizedBox(height: k.spacing.sm),
            Expanded(child: _buildList(context, entry)),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, CardGroupEntry entry) {
    final k = context.kuanto;
    final baseColor = entry.cardColor;
    final hsl = HSLColor.fromColor(baseColor);
    final lighterColor =
        hsl.withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0)).toColor();
    final darkerColor =
        hsl.withLightness((hsl.lightness - 0.15).clamp(0.0, 1.0)).toColor();
    final onColor =
        baseColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final lastFourDigits = entry.lastFourDigits;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: k.spacing.lg),
      padding: EdgeInsets.all(k.spacing.lg),
      decoration: BoxDecoration(
        borderRadius: k.radius.lgBorder,
        gradient: LinearGradient(
          colors: [lighterColor, darkerColor],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.credit_card_rounded, color: onColor, size: 22),
              SizedBox(width: k.spacing.sm),
              Expanded(
                child: Text(
                  entry.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: k.typography.h3.copyWith(color: onColor),
                ),
              ),
              if (onOpenCardDetail != null)
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onOpenCardDetail?.call();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: onColor,
                    backgroundColor: onColor.withAlpha(41),
                    padding: EdgeInsets.symmetric(
                      horizontal: k.spacing.md,
                      vertical: k.spacing.xs,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: k.radius.smBorder,
                    ),
                  ),
                  child: const Text('Ver cartão'),
                ),
            ],
          ),
          if (lastFourDigits != null) ...[
            SizedBox(height: k.spacing.xs),
            Text(
              '•••• $lastFourDigits',
              style: k.typography.bodySm.copyWith(
                color: onColor.withAlpha(217),
              ),
            ),
          ],
          SizedBox(height: k.spacing.lg),
          Text(
            isPrivate
                ? r'R$ •••••'
                : '${entry.isExpense ? '-' : '+'} '
                    '${CurrencyFormatter.format(entry.displayAmount)}',
            style: k.typography.moneyCard.copyWith(color: onColor),
          ),
          SizedBox(height: k.spacing.xs),
          Text(
            entry.count == 1
                ? '1 lançamento no cartão'
                : '${entry.count} lançamentos no cartão',
            style: k.typography.bodySm.copyWith(
              color: onColor.withAlpha(217),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context, CardGroupEntry entry) {
    final k = context.kuanto;
    final c = k.colors;

    return ListView.separated(
      controller: scrollController,
      padding: EdgeInsets.only(bottom: k.spacing.xxl),
      itemCount: entry.transactions.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        indent: k.spacing.lg,
        endIndent: k.spacing.lg,
        color: c.borderSubtle,
      ),
      itemBuilder: (context, index) {
        final transaction = entry.transactions[index];
        return TransactionTile(
          transaction: transaction,
          tag: transaction.tagId == null ? null : tagsById[transaction.tagId],
          isPrivate: isPrivate,
          onTap: () => onTapTransaction(transaction),
          onDelete: () => onDeleteTransaction(transaction),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(k.spacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.credit_card_off_rounded,
              size: 48,
              color: c.textTertiary,
            ),
            SizedBox(height: k.spacing.lg),
            Text(
              'Nenhum lançamento neste cartão',
              textAlign: TextAlign.center,
              style: k.typography.h3.copyWith(color: c.textPrimary),
            ),
            SizedBox(height: k.spacing.xxl),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
