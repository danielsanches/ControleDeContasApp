# Progresso — Contas Simples (Flutter)

App de controle financeiro pessoal (Android + web), dados 100% locais em SQLite.
Projeto C# original em `D:\GIt\ControleDeContas` fica mantido em paralelo (decisao do usuario: nao remover).

## 2026-10-31 — Migracao do sistema web C# para app Flutter
- App em Flutter (Android e web) com SQLite local; valores em centavos (int) para evitar erro de ponto flutuante.
- Regras de negocio portadas do C#: parcelas (ultima absorve arredondamento), despesa fixa (24 meses + recorrencia sob demanda), resumo mensal, relatorios.
- Backup/restauracao em JSON versao 1, mesmo formato do web, para migrar dados. Restaurar substitui tudo.
- Sem login: usuario unico. Web usa `sqflite_common_ffi_web` sem worker (o com worker falhou).
- Pendencia: dados do navegador ficam por navegador/dispositivo; sem sincronizacao entre eles.

## 2026-10-31 — Visual, tema e simplificacao
- Tema claro/escuro com escolha (Auto/Claro/Escuro) salva na tabela `preferencias` (banco v2).
- Funcao de transferencia removida por pedido de simplicidade; banco v3 apaga lancamentos de transferencia; restore ignora os que vierem de backups antigos.
- Pendencia: layout visto no navegador; falta validar em aparelho real.

## 2026-10-31 — Bloqueio por biometria (Android)
- `local_auth`; opcao em Mais > Seguranca, desligada por padrao; carencia de 15 s em segundo plano.
- Protege so a tela: banco SQLite e JSON de backup continuam sem criptografia (decisao: criptografar o banco nao se paga para uso pessoal).
- Pendencia: prompt real de biometria nao foi testado em aparelho (so com autenticador simulado).

## 2026-10-31 — Importacao da planilha .xls de movimentacoes
- `tools/xls_para_backup.py` converte a planilha em backup JSON (nao commitar o JSON gerado: tem dados pessoais).
- Anti-duplicidade: 60 "Pagamento de fatura" da conta ignorados (fecham com o total de faturas das abas de cartao) e 14 linhas "Fatura ..." (totais da propria planilha); 16 pagamentos do Itau mantidos (sem aba de cartao).
- Usuario restaurou o backup com sucesso.

## 2026-10-31 — Cartoes na tela de Lancamentos
- Compras de cartao viram uma linha por cartao com o total do mes; ao tocar abre o detalhe (total, pago/pendente, lista por dia).
- Deslizar a linha para a esquerda: marcar como pago, editar, excluir (`flutter_slidable`).
- "Pagar fatura": marca como pagas todas as pendentes do cartao no mes, com desfazer. Nao cria lancamento de pagamento (evita contar a fatura duas vezes).
- Decisao: o "mes" do cartao e a data da compra; o app nao tem ciclo de fechamento/vencimento.
- Pendencias / proximo passo:
  - Dia de fechamento/vencimento por cartao para o total bater com a fatura do banco.
  - Saldo inicial das contas nao entra no saldo do resumo (herdado do web).
  - Repositorio sem remoto Git; APK assinado com chave de debug; icone com 106 px.

## 2026-10-31 — Diagnostico: saldo de out/2026 negativo apos importar a planilha
- Causa: o app conta a compra de cartao na data da compra; o app de origem conta o gasto quando a fatura e paga (vencimento). Nao ha lancamento errado.
- Prova (jan/2023 a dez/2027): out/2026 despesas app 14.142,30 x origem 13.557,00; diferenca 585,30 = compras no cartao em out (4.422,82) - pagamentos de fatura em out (3.782,79 + 54,73).
- "Saldo anterior" -8.599,03 = compras de cartao ate set - pagamentos de fatura ignorados na importacao (= fatura em aberto). Na origem o acumulado e 0,00.
- Proximo passo (decisao pendente do usuario): contar o gasto do cartao no mes da FATURA (campo `fatura` por compra + dia de fechamento/vencimento por cartao). Exige banco v4, backup com campo opcional e reimportacao da planilha.
