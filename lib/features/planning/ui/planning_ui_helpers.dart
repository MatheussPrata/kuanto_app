import 'package:flutter/material.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';

/// Month names used by the planning screens (pt-BR).
const List<String> planningMonthNames = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

/// "Novembro 2026" for the given month.
String planningMonthLabel(DateTime month) =>
    '${planningMonthNames[month.month - 1]} ${month.year}';

/// Color used for budget progress according to how much was consumed.
Color planningStatusColor(double percent) {
  if (percent >= 100) return KuantoColorTokens.light().expense;
  if (percent >= 90) return const Color(0xFFFB8C00);
  if (percent >= 80) return KuantoColorTokens.light().warning;
  return KuantoColorTokens.light().income;
}
