import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';

/// Tela "Conectar IA": mostra a URL do servidor MCP do Kuanto para o
/// usuário colar no cliente de IA dele (Antigravity, Claude, OpenCode...).
///
/// O cliente descobre o login sozinho (OAuth): abre a página de login do
/// Kuanto, o usuário entra com a conta do aplicativo e autoriza.
class McpConnectPage extends StatelessWidget {
  const McpConnectPage({super.key});

  Future<void> _copyUrl(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: ApiEndpoints.mcpUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('URL do MCP copiada')),
    );
  }

  Future<void> _shareUrl() async {
    await Share.share(
      'Servidor MCP do Kuanto: ${ApiEndpoints.mcpUrl}',
      subject: 'Kuanto MCP',
    );
  }

  @override
  Widget build(BuildContext context) {
    final kuanto = context.kuanto;
    final colors = kuanto.colors;
    final type = kuanto.typography;
    final spacing = kuanto.spacing;
    final radius = kuanto.radius;

    return Scaffold(
      appBar: AppBar(title: const Text('Conectar IA')),
      body: ListView(
        padding: EdgeInsets.all(spacing.lg),
        children: [
          Text(
            'Use seus dados do Kuanto na sua IA',
            style: type.h3,
          ),
          SizedBox(height: spacing.sm),
          Text(
            'Conecte o Kuanto a clientes de IA compatíveis com MCP, como '
            'Antigravity, Claude e OpenCode. A IA poderá ver o resumo do '
            'mês, listar transações e lançar gastos na sua conta.',
            style: type.bodyMd.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.xl),

          // URL do servidor
          const Text('URL do servidor MCP',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: spacing.sm),
          Card(
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.md,
                      vertical: spacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface2,
                      borderRadius: BorderRadius.circular(radius.md),
                      border: Border.all(color: colors.borderSubtle),
                    ),
                    child: SelectableText(
                      ApiEndpoints.mcpUrl,
                      style: type.bodyMd.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  FilledButton.icon(
                    onPressed: () => _copyUrl(context),
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('Copiar URL'),
                  ),
                  SizedBox(height: spacing.sm),
                  OutlinedButton.icon(
                    onPressed: _shareUrl,
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Compartilhar URL'),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: spacing.xl),

          // Passo a passo
          const Text('Como conectar',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: spacing.sm),
          Card(
            child: Column(
              children: [
                _step(
                  context,
                  number: '1',
                  title: 'Adicione o servidor no cliente de IA',
                  subtitle:
                      'Nas configurações de MCP do Antigravity, Claude ou '
                      'outro cliente, adicione um servidor com a URL acima.',
                ),
                const Divider(height: 1),
                _step(
                  context,
                  number: '2',
                  title: 'Entre com sua conta do Kuanto',
                  subtitle:
                      'O cliente abre a página de login do Kuanto no '
                      'navegador. Entre com o mesmo e-mail e senha do '
                      'aplicativo e autorize.',
                ),
                const Divider(height: 1),
                _step(
                  context,
                  number: '3',
                  title: 'Pronto',
                  subtitle:
                      'A IA passa a enxergar somente os dados da sua conta. '
                      'Você pode revogar o acesso quando quiser em '
                      '${ApiEndpoints.loginUrl}.',
                ),
              ],
            ),
          ),
          SizedBox(height: spacing.xl),

          // Permissões
          Container(
            padding: EdgeInsets.all(spacing.lg),
            decoration: BoxDecoration(
              color: colors.brandPrimaryContainer,
              borderRadius: BorderRadius.circular(radius.lg),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline,
                    color: colors.brandPrimaryOnContainer),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Text(
                    'Sua senha nunca é compartilhada com a IA. A conexão usa '
                    'o mesmo padrão de login de serviços como o Figma, e '
                    'cada conta enxerga apenas os próprios dados.',
                    style: type.bodyMd.copyWith(
                      color: colors.brandPrimaryOnContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _step(
    BuildContext context, {
    required String number,
    required String title,
    required String subtitle,
  }) {
    final colors = context.kuanto.colors;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: colors.brandPrimary,
        child: Text(
          number,
          style: TextStyle(
            color: colors.textOnBrand,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
    );
  }
}
