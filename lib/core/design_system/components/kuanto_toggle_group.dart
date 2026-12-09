import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Escopo de visualização financeira (Individual vs Casal).
enum KuantoScopeMode { individual, couple }

/// Toggle visual dedicado **Individual ↔ Casal** do Kuanto 3.0.
///
/// Usa `brandPrimary` no modo Individual e `coupleAccent` no modo Casal,
/// com haptic feedback e `Semantics` acessível.
class KuantoToggleGroup extends StatelessWidget {
  const KuantoToggleGroup({
    required this.value,
    required this.onChanged,
    super.key,
    this.individualLabel = 'Individual',
    this.coupleLabel = 'Casal',
  });

  final KuantoScopeMode value;
  final ValueChanged<KuantoScopeMode> onChanged;
  final String individualLabel;
  final String coupleLabel;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: k.radius.mdBorder,
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ToggleItem(
              label: individualLabel,
              icon: Icons.person_outline_rounded,
              selected: value == KuantoScopeMode.individual,
              activeBg: c.surface1,
              activeFg: c.brandPrimary,
              activeBorder: c.borderBrand,
              onTap: () {
                if (value != KuantoScopeMode.individual) {
                  HapticFeedback.selectionClick();
                  onChanged(KuantoScopeMode.individual);
                }
              },
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ToggleItem(
              label: coupleLabel,
              icon: Icons.favorite_outline_rounded,
              selected: value == KuantoScopeMode.couple,
              activeBg: c.coupleContainer,
              activeFg: c.coupleAccent,
              activeBorder: c.coupleAccent,
              onTap: () {
                if (value != KuantoScopeMode.couple) {
                  HapticFeedback.selectionClick();
                  onChanged(KuantoScopeMode.couple);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleItem extends StatelessWidget {
  const _ToggleItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeBg,
    required this.activeFg,
    required this.activeBorder,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color activeBg;
  final Color activeFg;
  final Color activeBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: k.radius.smBorder,
          border: Border.all(
            color: selected ? activeBorder.withAlpha(128) : Colors.transparent,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: k.radius.smBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? activeFg : c.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: k.typography.labelMd.copyWith(
                        color: selected ? activeFg : c.textSecondary,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Controle segmentado genérico (2 a 4 opções) do Kuanto 3.0.
class KuantoSegmentedControl<T> extends StatelessWidget {
  const KuantoSegmentedControl({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: k.radius.mdBorder,
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(
        children: options.entries.map((entry) {
          final isSelected = entry.key == selected;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: entry.value,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  color: isSelected ? c.surface1 : Colors.transparent,
                  borderRadius: k.radius.smBorder,
                  boxShadow: isSelected ? k.elevation.level1 : const [],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: k.radius.smBorder,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!isSelected) {
                        HapticFeedback.selectionClick();
                        onChanged(entry.key);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 9,
                      ),
                      child: Text(
                        entry.value,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: k.typography.labelMd.copyWith(
                          color: isSelected ? c.textPrimary : c.textSecondary,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
