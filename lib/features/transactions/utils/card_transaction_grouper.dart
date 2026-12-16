import 'package:flutter/material.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

sealed class TransactionListEntry {
  const TransactionListEntry();
}

class SingleTransactionEntry extends TransactionListEntry {
  final Transaction transaction;

  const SingleTransactionEntry(this.transaction);
}

class CardGroupEntry extends TransactionListEntry {
  final String groupKey;
  final String? creditCardId;
  final CreditCardItem? card;
  final List<Transaction> transactions;
  final double netExpenseTotal;
  final DateTime latestDate;

  const CardGroupEntry({
    required this.groupKey,
    required this.creditCardId,
    required this.card,
    required this.transactions,
    required this.netExpenseTotal,
    required this.latestDate,
  });

  String get displayName => (card != null && card!.name.trim().isNotEmpty)
      ? card!.name.trim()
      : 'Cartão de Crédito';

  Color get cardColor => card?.cardColor ?? const Color(0xFF6200EE);

  int get count => transactions.length;

  bool get isExpense => netExpenseTotal >= 0;

  double get displayAmount => netExpenseTotal.abs();

  String? get lastFourDigits {
    final value = card?.lastFourDigits;
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }
}

class CardTransactionGrouper {
  const CardTransactionGrouper._();

  static const String unassignedCardGroupKey = 'unassigned_credit_card';

  static const String _cardKeyPrefix = 'card:';

  static bool isCardTransaction(Transaction t) {
    if (t.creditCardId != null && t.creditCardId!.trim().isNotEmpty) {
      return true;
    }
    return t.paymentMethod.trim().toLowerCase() ==
        PaymentMethods.creditCard.toLowerCase();
  }

  static String? groupKeyFor(Transaction t) {
    if (t.creditCardId != null && t.creditCardId!.trim().isNotEmpty) {
      return '$_cardKeyPrefix${t.creditCardId!.trim()}';
    }
    if (isCardTransaction(t)) return unassignedCardGroupKey;
    return null;
  }

  static List<TransactionListEntry> group(
    List<Transaction> transactions, {
    required Map<String, CreditCardItem> cardsById,
  }) {
    final slots = <({String? groupKey, Transaction? transaction})>[];
    final grouped = <String, List<Transaction>>{};

    for (final transaction in transactions) {
      final key = groupKeyFor(transaction);
      if (key == null) {
        slots.add((groupKey: null, transaction: transaction));
        continue;
      }

      if (!grouped.containsKey(key)) {
        grouped[key] = <Transaction>[];
        slots.add((groupKey: key, transaction: null));
      }
      grouped[key]!.add(transaction);
    }

    final entries = <TransactionListEntry>[];

    for (final slot in slots) {
      final key = slot.groupKey;
      if (key == null) {
        entries.add(SingleTransactionEntry(slot.transaction!));
        continue;
      }

      final groupTransactions = grouped[key]!;
      groupTransactions.sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        return b.createdAt.compareTo(a.createdAt);
      });

      final creditCardId = key.startsWith(_cardKeyPrefix)
          ? key.substring(_cardKeyPrefix.length)
          : null;

      var netExpenseTotal = 0.0;
      var latestDate = groupTransactions.first.date;
      for (final transaction in groupTransactions) {
        netExpenseTotal +=
            transaction.isExpense ? transaction.amount : -transaction.amount;
        if (transaction.date.isAfter(latestDate)) {
          latestDate = transaction.date;
        }
      }

      entries.add(
        CardGroupEntry(
          groupKey: key,
          creditCardId: creditCardId,
          card: creditCardId == null ? null : cardsById[creditCardId],
          transactions: groupTransactions,
          netExpenseTotal: netExpenseTotal,
          latestDate: latestDate,
        ),
      );
    }

    return entries;
  }
}
