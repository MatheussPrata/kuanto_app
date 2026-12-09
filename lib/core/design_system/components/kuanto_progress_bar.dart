import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Barra de progresso financeira acessível do Kuanto 3.0.
///
/// Nunca comunica status apenas por cor: quando [showStatusLabel] está ativo,
/// exibe porcentagem textual + ícone semântico + rótulo ("No previsto",
/// "Atenção", "Excedido").
class KuantoProgressBar extends StatelessWidget {
  const KuantoProgressBar({
    required this.progress,
    super.key,
    this.secondaryProgress,
    this.height = 8,
    this.color,
    this.secondaryColor,
    this.trackColor,
    this.showPercentage = false,
    this.showStatusLabel = false,
    this.semanticLabel,
    this.warningThreshold = 0.85,
  });

  /// Progresso principal (`0.0` a `1.0+`, podendo exceder `1.0` para orçamentos).
  final double progress;

  /// Segundo segmento opcional (ex.: contribuição do parceiro em cofres do casal).
  final double? secondaryProgress;

  final double height;
  final Color? color;
  final Color? secondaryColor;
  final Color? trackColor;
  final bool showPercentage;
  final bool showStatusLabel;
  final String? semanticLabel;
  final double warningThreshold;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    final clampedPrimary = progress.clamp(0.0, 1.0);
    final clampedSecondary =
        ((secondaryProgress ?? 0.0) + clampedPrimary).clamp(0.0, 1.0);
    final pctInt = (progress * 100).round();

    final bool isOver = progress > 1.0;
    final bool isWarning = !isOver && progress >= warningThreshold;

    final Color resolvedColor = color ??
        (isOver
            ? c.expense
            : isWarning
                ? c.warning
                : c.brandPrimary);

    final (IconData statusIcon, String statusText) = isOver
        ? (Icons.error_outline_rounded, 'Excedido')
        : isWarning
            ? (Icons.warning_amber_rounded, 'Atenção')
            : (Icons.check_circle_outline_rounded, 'No previsto');

    return Semantics(
      label: semanticLabel ?? '$pctInt% concluído — $statusText',
      value: '$pctInt%',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: k.radius.fullBorder,
            child: SizedBox(
              height: height,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxW = constraints.maxWidth;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: trackColor ?? c.surface3),
                      if (secondaryProgress != null && secondaryProgress! > 0)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            width: maxW * clampedSecondary,
                            color: secondaryColor ?? c.coupleAccent,
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          width: maxW * clampedPrimary,
                          decoration: BoxDecoration(
                            color: resolvedColor,
                            borderRadius: k.radius.fullBorder,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (showPercentage || showStatusLabel) ...[
            SizedBox(height: k.spacing.xs + 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (showStatusLabel)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 14, color: resolvedColor),
                      SizedBox(width: k.spacing.xs),
                      Text(
                        statusText,
                        style: k.typography.labelMd.copyWith(
                          color: resolvedColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  )
                else
                  const SizedBox.shrink(),
                if (showPercentage)
                  Text(
                    '$pctInt%',
                    style: k.typography.labelMd.copyWith(
                      color: isOver ? c.expense : c.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
