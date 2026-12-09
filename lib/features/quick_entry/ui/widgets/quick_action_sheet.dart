import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/features/quick_entry/ui/widgets/quick_entry_bottom_sheet.dart';

/// Exibe o hub unificado de entrada rápida (Kuanto 3.0), disparado pelo
/// FAB central dockado na barra inferior.
Future<void> showQuickActionSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  return KuantoModalSheet.show<void>(
    context: context,
    title: 'Novo registro',
    subtitle: 'Escolha como prefere lançar em segundos',
    builder: (sheetCtx) => _QuickActionSheetBody(parentContext: context),
  );
}

class _QuickActionSheetBody extends StatelessWidget {
  const _QuickActionSheetBody({required this.parentContext});

  final BuildContext parentContext;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: k.spacing.md,
          crossAxisSpacing: k.spacing.md,
          childAspectRatio: 1.38,
          children: [
            _ActionTile(
              icon: Icons.mic_none_rounded,
              title: 'Voz ou Texto',
              subtitle: 'Ex: "50 café no Nubank"',
              accent: c.brandPrimary,
              onTap: () {
                Navigator.of(context).pop();
                showQuickEntryBottomSheet(parentContext);
              },
            ),
            _ActionTile(
              icon: Icons.edit_note_rounded,
              title: 'Manual',
              subtitle: 'Despesa ou receita completa',
              accent: c.info,
              onTap: () {
                Navigator.of(context).pop();
                parentContext.push(
                  RouteNames.transactionForm,
                  extra: {'isEditing': false, 'isExpense': true},
                );
              },
            ),
            _ActionTile(
              icon: Icons.qr_code_scanner_rounded,
              title: 'Cupom NFC-e',
              subtitle: 'Ler QR Code da nota fiscal',
              accent: c.coupleAccent,
              onTap: () {
                Navigator.of(context).pop();
                parentContext.push(RouteNames.receiptScanner);
              },
            ),
            _ActionTile(
              icon: Icons.upload_file_rounded,
              title: 'Importar Extrato',
              subtitle: 'PDF, OFX ou CSV do banco',
              accent: c.warning,
              onTap: () {
                Navigator.of(context).pop();
                parentContext.push(RouteNames.imports);
              },
            ),
          ],
        ),
        SizedBox(height: k.spacing.md),
        KuantoOutlinedButton(
          label: 'Registrar receita',
          icon: Icons.south_west_rounded,
          onPressed: () {
            Navigator.of(context).pop();
            parentContext.push(
              RouteNames.transactionForm,
              extra: {'isEditing': false, 'isExpense': false},
            );
          },
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return KuantoCard(
      variant: KuantoCardVariant.subtle,
      padding: EdgeInsets.all(k.spacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withAlpha(k.isDark ? 40 : 28),
              borderRadius: k.radius.mdBorder,
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: k.typography.labelLg.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: k.typography.caption.copyWith(color: c.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
