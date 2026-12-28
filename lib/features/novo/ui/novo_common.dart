import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';

String money(double v) => CurrencyFormatter.format(v);

String signedMoney(double v) =>
    '${v < 0 ? '-' : '+'} ${CurrencyFormatter.format(v.abs())}';

const monthNamesPt = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String monthLabel(DateTime d) => '${monthNamesPt[d.month - 1]} de ${d.year}';

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day == today) return 'Hoje';
  if (day == today.subtract(const Duration(days: 1))) return 'Ontem';
  if (day == today.add(const Duration(days: 1))) return 'Amanhã';
  return '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

IconData accountIcon(String type) => switch (type) {
  'savings' => Icons.savings_rounded,
  'wallet' => Icons.account_balance_wallet_rounded,
  'other' => Icons.wallet_rounded,
  _ => Icons.account_balance_rounded,
};

class NovoSectionTitle extends StatelessWidget {
  const NovoSectionTitle(
    this.title, {
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: k.typography.h3.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class NovoEmpty extends StatelessWidget {
  const NovoEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(
          color: c.surface1,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.borderSubtle.withAlpha(140)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 26, color: c.brandPrimary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: k.typography.h3.copyWith(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: k.typography.bodyMd.copyWith(color: c.textSecondary),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: c.brandPrimary,
                  foregroundColor: c.textOnBrand,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void novoSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> novoConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class NovoMoneyField extends StatelessWidget {
  const NovoMoneyField({
    super.key,
    required this.controller,
    required this.label,
  });

  final TextEditingController controller;
  final String label;

  static double parse(TextEditingController controller) =>
      FormHelper.parseBRL(controller.text) *
      (controller.text.trim().startsWith('-') ? -1 : 1);

  static String initial(double value) =>
      value == 0 ? '' : CurrencyFormatter.format(value);

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [BRLTextInputFormatter()],
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class NovoTextField extends StatelessWidget {
  const NovoTextField({
    super.key,
    required this.controller,
    required this.label,
    this.keyboardType,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class PersonSelector extends StatelessWidget {
  const PersonSelector({
    super.key,
    required this.couple,
    required this.value,
    required this.onChanged,
    this.label = 'Quem pagou',
  });

  final CoupleProfile couple;
  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'me', label: Text(couple.meName)),
            ButtonSegment(value: 'partner', label: Text(couple.partnerName)),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      ],
    );
  }
}

class AccountSelector extends StatelessWidget {
  const AccountSelector({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
    this.label = 'Conta',
  });

  final List<NovoAccount> accounts;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      value: accounts.any((a) => a.id == value) ? value : null,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Sem conta vinculada'),
        ),
        for (final a in accounts)
          DropdownMenuItem<String?>(value: a.id, child: Text(a.name)),
      ],
      onChanged: onChanged,
    );
  }
}

/// Caixa de icone arredondada das linhas (padrao do desenho aprovado).
class NovoIconBox extends StatelessWidget {
  const NovoIconBox({
    super.key,
    required this.icon,
    this.color,
    this.background,
    this.size = 44,
  });

  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? c.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, size: size * 0.5, color: color ?? c.brandPrimary),
    );
  }
}

/// Avatar com inicial (perfis do casal / cabecalho).
class NovoAvatar extends StatelessWidget {
  const NovoAvatar({
    super.key,
    required this.name,
    required this.color,
    this.size = 46,
  });

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
