# Kuanto Novo — contrato com a Fase 1 (backend) e caminho para virar oficial

> **Atualização 28/12/2026 16:49 (decisão do Matheus):** a nova cara vira
> atualização do mesmo Kuanto — `applicationId com.kuanto.gastos`, nome
> "Kuanto", mesma assinatura, `versionCode` maior, dados e login
> preservados. `com.kuanto.novo` sai de cena como caminho de entrega.
> O payload da Fase 1 segue desligado até o deploy futuro do backend.

Data: 28/12/2026. App novo = segundo app (`com.kuanto.novo`, nome provisório
"Kuanto Novo") ao lado do antigo (`com.kuanto.gastos`), mesmo login, mesmo
backend/motor. **Nada aqui substitui o app antigo nesta execução.**

Decisão do Matheus (28/12 14:32): testar a nova cara no segundo app; **se ele
gostar**, depois ela vira atualização oficial substituindo o antigo; se não
gostar, o antigo segue oficial. Troca oficial só com aprovação dele depois do
teste.

## O que já sincroniza de verdade hoje

Lançamentos (receita/despesa/parcelado), categorias, subcategorias, cartões,
recorrentes, orçamento (individual e casal), metas, tags, cupons itemizados e
alertas — tudo pelas tabelas e pelo sync existentes. Aparece no app antigo e
no MCP como sempre.

## Camada nova (contas, dívidas, investimentos, acerto, extras)

Enquanto a Fase 1 não estiver implantada, essas entidades vivem em JSON
versionado nas chaves `appSettings` `novo_*_v1` (uma por coleção, envelope
`{version, updatedAt, items, deleted}`), que já viajam no sync atual e no
backup JSON. O app antigo guarda as chaves sem conhecer o conteúdo.

Limites honestos dessa ponte:

- Sync é por chave inteira: dois aparelhos editando a mesma coleção offline
  ao mesmo tempo resolvem por último push (merge local por `id + updatedAt`
  reduz, mas não elimina). Não é multiaparelho perfeito ainda.
- Restaurar um backup antigo (sem as chaves `novo_*`) pode apagar a camada
  nova naquele aparelho; o sync repõe a partir do servidor se a chave local
  não tiver sido sobrescrita e empurrada. Fazer backup novo antes de testar
  restauração.
- Transferência, aporte/resgate e acerto não viram `transaction` (de
  propósito, igual à spec da Fase 1): não poluem receita/despesa nem
  relatórios do app antigo. Pagar parcela de dívida gera despesa real
  vinculada (`transactionId` guardado no pagamento).

## Contrato com a Fase 1 (`/api/finance` + listas no sync)

Spec da Fase 1 (branch `fase1-kuanto-novo-backend`): tabelas
`financial_accounts`, `account_transfers`, `couple_settlements`, `debts`,
`debt_payments`, `investments`, `investment_movements`; colunas novas em
`transactions` (`account_id`, `paid_by_user_id`, `is_shared`, `split_type`,
`split_percent` = parte do **parceiro**), `recurring_transactions` e
`credit_cards`; rotas `/api/finance/*`; sync aceita as listas `accounts`,
`accountTransfers`, `debts`, `debtPayments`, `investments`,
`investmentMovements`, `coupleSettlements` e os campos novos da transação,
preservando valores quando o app antigo não manda os campos.

No app, `lib/features/novo/data/novo_sync_payload.dart` já monta esse payload
(incluindo a conversão `splitPercentMe` → parte do parceiro) e está desligado
por `kNovoBackendSyncEnabled = false`. Para ligar, depois do deploy da
Fase 1 com backup + health + smoke do app antigo:

1. Ligar a flag e enviar o payload junto no push do `SyncService`.
2. Ler as listas novas no pull e gravar na camada local (ou trocar o
   repositório JSON por tabelas Drift próprias).
3. Migrar uma vez os dados `novo_*_v1` locais para o servidor e só então
   parar de escrever nas chaves.
4. Conferir nos dois apps: lançamento compartilhado, saldo de conta
   (ignora cartão), acerto zerando, dívida e patrimônio batendo.

Regras já espelhadas no app: saldo de conta ignora lançamento de cartão;
patrimônio = contas + investimentos + cofres − dívidas; transferência fora
de receita/despesa; acerto só de despesa compartilhada paga.

## Se o Matheus aprovar virar o oficial (depois do teste)

O caminho está preparado porque o motor e os dados são os mesmos. O que
mudaria, numa execução própria e aprovada:

1. **applicationId**: voltar para `com.kuanto.gastos` (é o que faz o Android
   tratar como atualização do app instalado, mantendo dados locais/sessão).
   Exige a mesma chave de assinatura do app antigo no CI.
2. **Nome e ícone**: trocar "Kuanto Novo" + selo N pelo nome/ícone finais
   aprovados (label no manifest, título do app, mipmaps).
3. **Deep link/widgets**: scheme volta a `kuantoapp://` e actions de widget
   voltam a `com.kuanto.gastos.*` (ou manter os novos e migrar widgets).
4. **Versão**: `versionCode` maior que o último do antigo para o Android
   aceitar como atualização.
5. **Dados**: nada a migrar no servidor (mesmo backend). No aparelho, o banco
   local do antigo é reaproveitado; a camada `novo_*_v1` já está nas
   `appSettings` sincronizadas. Testar atualização por cima numa cópia antes.
6. **Repositório**: publicar a partir do repo do app oficial ou apontar o
   repo novo como oficial, com os secrets de assinatura configurados.
7. Desinstalar o app de teste (`com.kuanto.novo`) só depois de confirmar a
   atualização oficial funcionando.

Se ele não gostar: desinstala o segundo app e o antigo segue oficial, sem
nenhuma mudança de dados (a camada nova fica inofensiva nas appSettings).
