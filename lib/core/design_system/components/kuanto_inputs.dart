import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuanto_app/core/design_system/theme/kuanto_theme.dart';

/// Campo de texto padronizado do Kuanto 3.0.
///
/// Estados de erro sempre exibem ícone `Icons.error_outline_rounded` + mensagem
/// textual (nunca apenas borda vermelha).
class KuantoTextField extends StatelessWidget {
  const KuantoTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.errorText,
    this.helperText,
    this.prefixIcon,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.enabled = true,
    this.maxLines = 1,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? errorText;
  final String? helperText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool enabled;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: k.typography.labelLg.copyWith(
              color: hasError ? c.expense : c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: k.spacing.xs + 2),
        ],
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          obscureText: obscureText,
          enabled: enabled,
          maxLines: maxLines,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          onFieldSubmitted: onSubmitted,
          validator: validator,
          style: k.typography.bodyLg.copyWith(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: prefixIcon != null
                ? Icon(
                    prefixIcon,
                    size: 20,
                    color: hasError ? c.expense : c.textSecondary,
                  )
                : null,
            suffixIcon: suffix,
            enabledBorder: OutlineInputBorder(
              borderRadius: k.radius.mdBorder,
              borderSide: BorderSide(
                color: hasError ? c.expense : c.borderStrong,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: k.radius.mdBorder,
              borderSide: BorderSide(
                color: hasError ? c.expense : c.borderBrand,
                width: 2,
              ),
            ),
          ),
        ),
        if (hasError) ...[
          SizedBox(height: k.spacing.xs + 2),
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 15, color: c.expense),
              SizedBox(width: k.spacing.xs),
              Expanded(
                child: Text(
                  errorText!,
                  style: k.typography.bodySm.copyWith(
                    color: c.expense,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ] else if (helperText != null && helperText!.isNotEmpty) ...[
          SizedBox(height: k.spacing.xs + 2),
          Text(
            helperText!,
            style: k.typography.caption.copyWith(color: c.textTertiary),
          ),
        ],
      ],
    );
  }
}

/// Chip de filtro/seleção padronizado do Kuanto 3.0.
class KuantoChip extends StatelessWidget {
  const KuantoChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
    this.icon,
    this.accentColor,
    this.semanticLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;
  final Color? accentColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final accent = accentColor ?? c.brandPrimary;

    final bg = selected
        ? (accentColor != null
            ? accent.withAlpha(k.isDark ? 45 : 28)
            : c.brandPrimaryContainer)
        : c.surface2;
    final fg = selected
        ? (accentColor != null ? accent : c.brandPrimaryOnContainer)
        : c.textSecondary;
    final border = selected ? accent.withAlpha(140) : c.borderSubtle;

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: k.radius.fullBorder,
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelected == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onSelected!();
                },
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: k.spacing.md,
              vertical: k.spacing.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: fg),
                  SizedBox(width: k.spacing.xs + 2),
                ],
                Text(
                  label,
                  style: k.typography.labelMd.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip específico de categoria com indicador de cor acessível e `semanticLabel`.
class KuantoCategoryChip extends StatelessWidget {
  const KuantoCategoryChip({
    required this.label,
    required this.color,
    super.key,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return KuantoChip(
      label: label,
      icon: icon ?? Icons.label_outline_rounded,
      selected: selected,
      accentColor: color,
      semanticLabel: 'Categoria $label',
      onSelected: onTap,
    );
  }
}

/// Switch padronizado do Kuanto 3.0.
class KuantoSwitch extends StatelessWidget {
  const KuantoSwitch({
    required this.value,
    required this.onChanged,
    super.key,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;

    return Semantics(
      toggled: value,
      label: semanticLabel,
      child: Switch.adaptive(
        value: value,
        onChanged: onChanged == null
            ? null
            : (next) {
                HapticFeedback.selectionClick();
                onChanged!(next);
              },
        activeColor: c.brandPrimary,
        activeTrackColor: c.brandPrimaryContainer,
        inactiveThumbColor: c.textSecondary,
        inactiveTrackColor: c.surface3,
      ),
    );
  }
}
