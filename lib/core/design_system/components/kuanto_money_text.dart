import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Escala visual do [KuantoMoneyText].
enum KuantoMoneySize { hero, card, row }

/// Semântica de cor do [KuantoMoneyText].
enum KuantoMoneyTone { neutral, income, expense, brand, couple }

/// Exibe valores monetários em `R$` com `FontFeature.tabularFigures()`,
/// formatação pt-BR consistente e suporte nativo ao **Modo Privacidade**.
class KuantoMoneyText extends StatelessWidget {
  const KuantoMoneyText({
    required this.amount,
    super.key,
    this.size = KuantoMoneySize.card,
    this.tone = KuantoMoneyTone.neutral,
    this.showSign = false,
    this.isPrivate = false,
    this.currencySymbol = 'R\$',
    this.textAlign,
    this.maxLines = 1,
    this.colorOverride,
  });

  final double amount;
  final KuantoMoneySize size;
  final KuantoMoneyTone tone;
  final bool showSign;
  final bool isPrivate;
  final String currencySymbol;
  final TextAlign? textAlign;
  final int maxLines;
  final Color? colorOverride;

  static final NumberFormat _brFormat = NumberFormat('#,##0.00', 'pt_BR');

  String _formatAmount() {
    final absFormatted = _brFormat.format(amount.abs());
    if (showSign) {
      if (amount > 0) return '+$currencySymbol $absFormatted';
      if (amount < 0) return '-$currencySymbol $absFormatted';
    } else if (amount < 0) {
      return '-$currencySymbol $absFormatted';
    }
    return '$currencySymbol $absFormatted';
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    final baseStyle = switch (size) {
      KuantoMoneySize.hero => k.typography.moneyHero,
      KuantoMoneySize.card => k.typography.moneyCard,
      KuantoMoneySize.row => k.typography.moneyRow,
    };

    final color = colorOverride ??
        switch (tone) {
          KuantoMoneyTone.neutral => c.textPrimary,
          KuantoMoneyTone.income => c.income,
          KuantoMoneyTone.expense => c.expense,
          KuantoMoneyTone.brand => c.brandPrimary,
          KuantoMoneyTone.couple => c.coupleAccent,
        };

    final displayText = isPrivate ? '$currencySymbol •••••' : _formatAmount();
    final semanticsText =
        isPrivate ? 'Valor oculto pelo modo privacidade' : _formatAmount();

    return Semantics(
      label: semanticsText,
      child: ExcludeSemantics(
        child: Text(
          displayText,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: baseStyle.copyWith(
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
