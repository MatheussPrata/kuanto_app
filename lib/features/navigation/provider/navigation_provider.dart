import "package:flutter_riverpod/flutter_riverpod.dart";

/// Index of the tab currently selected in the main bottom navigation bar.
final bottomNavIndexProvider = StateProvider<int>((ref) => AppTab.home);

/// Abas do Kuanto Novo (estilo banco): Início, Extrato, Casal e Mais.
/// O botão + central abre o lançamento rápido e não é uma aba.
abstract final class AppTab {
  static const int home = 0;
  static const int extrato = 1;
  static const int casal = 2;
  static const int more = 3;

  // Aliases das abas antigas (widgets/atalhos) apontando para a aba Mais.
  static const int cards = more;
  static const int planning = more;
  static const int reports = more;
}
