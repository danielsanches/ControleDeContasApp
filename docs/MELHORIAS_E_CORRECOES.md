# Plano de Melhorias e Correções — Contas Simples

Documento gerado a partir da auditoria técnica do código, testes automatizados, desempenho e segurança da versão `1.1.6+10`.

## Baseline da Auditoria (2026-12-31)

- **Análise estática (`flutter analyze`):** 0 erros, 0 warnings (apenas avisos `info` de depreciação futura do SDK Flutter).
- **Suíte de testes (`flutter test --coverage`):** **124/124** testes passando.
- **Cobertura global de linhas:** **69,3%** (`3486 / 5033` linhas instrumentadas).

---

## Pacote 1 — Correções em Lançamentos, Recorrências e Relatórios

### Alta Prioridade

- [ ] **1.1 Permitir editar lançamentos vinculados a conta, cartão ou categoria arquivados**
  - **Onde:** `lib/viewmodel/lancamento_form_viewmodel.dart` (`carregar`) e `lib/ui/lancamento_form_page.dart`.
  - **Problema:** `carregar()` busca somente contas, cartões e categorias ativos. Ao editar um lançamento histórico cujo cartão/conta foi arquivado, o campo *"Pago com / Conta"* fica `null` e o validador bloqueia o salvamento (obrigando a trocar a origem histórica). Quando a categoria está arquivada, o dropdown exibe falsamente *"Sem categoria"*.
  - **Correção proposta:** Na edição (`existente != null`), incluir na lista de opções do formulário a conta, o cartão e/ou a categoria do lançamento editado mesmo que estejam arquivados (identificando com sufixo `(arquivado)` se necessário), sem exibi-los em novos lançamentos.
  - **Teste esperado:** Editar descrição/valor de lançamento cujo cartão e categoria foram arquivados e salvar preservando `cartaoId` e `categoriaId` originais.

- [ ] **1.2 Limpar estado completo ao usar "Salvar e criar outra"**
  - **Onde:** `lib/ui/lancamento_form_page.dart` (`_salvar`) e `lib/viewmodel/lancamento_form_viewmodel.dart` (`salvar`).
  - **Problema:** Ao tocar em *"Salvar e criar outra"*, `_fixa`, `_parcelado`, `_parcelas.text` e `_sugestao` permanecem ativos do lançamento anterior (ocultos no fim da rolagem), fazendo o próximo gasto avulso ser salvo acidentalmente como parcelado ou fixo. Além disso, `_recentes` recebe `l` com o valor total cheio em vez do valor unitário da parcela.
  - **Correção proposta:** Resetar `_fixa = false`, `_parcelado = false`, `_sugestao = null`, `_parcelas.clear()` em `criarOutra: true` e registrar em `_recentes` o valor efetivo da 1ª ocorrência gravada (ou consultar o banco na checagem de duplicidade).
  - **Teste esperado:** Teste de widget criando compra parcelada em `3x` via *"Salvar e criar outra"* seguido de compra avulsa, validando switches desmarcados, campo de parcelas limpo e apenas 1 registro criado para a segunda compra.

- [ ] **1.3 Alinhar lançamentos "Sem categoria" entre Início, Lançamentos e Relatórios**
  - **Onde:** `lib/data/relatorio.dart` (`RelatorioServico.obter`) e `lib/ui/home_page.dart` (`_GastosCard`).
  - **Problema:** *"Sem categoria"* (`categoriaId == null`) é o valor padrão do formulário, mas `RelatorioServico.obter` filtra `AND categoria_id IS NOT NULL` e exige `l.tipo == cat.tipo`. Isso faz `totalDespesas`, `totalReceitas` e `saldoLiquido` em **Relatórios** divergirem de **Início** e **Lançamentos**, além de distorcer o gráfico de rosca da Home (que exibe o total geral no centro, mas desenha apenas fatias categorizadas).
  - **Correção proposta:** Agrupar lançamentos com `categoria_id IS NULL` (quando nenhum filtro específico de categoria estiver ativo) em um grupo sintético `"Sem categoria"` (ícone `bi-tag`, cor neutra) nos relatórios e no gráfico da Home.
  - **Teste esperado:** Lançar despesa sem categoria e validar que `Relatorio.totalDespesas` e a soma das fatias batem com `Repositorio.totaisMes`.

- [ ] **1.4 Impor limite seguro de dígitos/valor em `MoedaFormatter` e `centavosDe`**
  - **Onde:** `lib/ui/util.dart` (`MoedaFormatter`, `centavosDe`), `lib/ui/lancamento_form_page.dart` e `lib/ui/contas_page.dart`.
  - **Problema:** `int.parse(digitos)` sem teto lança `FormatException` ao colar textos longos com números (ex.: linha digitável de boleto/Pix com > 18 dígitos), perde precisão em `int` na Web acima de `2^53 - 1` e permite valores irreais que quebram somas e layout.
  - **Correção proposta:** Limitar a entrada a no máximo 11 ou 12 dígitos (ex.: até `R$ 999.999.999,99` = `99999999999` centavos) e usar `int.tryParse` com fallback seguro.
  - **Teste esperado:** Teste unitário em `MoedaFormatter` e `centavosDe` colando string de 44 dígitos sem exceção e respeitando o teto definido.

### Média Prioridade

- [ ] **1.5 Corrigir geração de recorrências fixas após o 24º mês e sincronizar com Relatórios**
  - **Onde:** `lib/data/repositorio.dart` (`garantirRecorrenciasFixasNoMes`) e `lib/data/relatorio.dart` (`obter`).
  - **Problemas:**
    1. `garantirRecorrenciasFixasNoMes` calcula o dia de compra a partir de `inicio = grupo.first`: se o usuário alterou o dia em *"Este e os próximos"* no meio da série (ex.: dia 05 → dia 20), o 25º mês volta a ser gerado no dia 05 (e pode deslocar o ciclo da fatura no cartão).
    2. `modelo = grupo.last` copia valor/descrição/observação da última ocorrência mesmo quando ela teve edição pontual (*"apenas este"*).
    3. `RelatorioServico.obter` não garante recorrências fixas do período consultado: se um lançamento avulso virar fixo na edição, os meses futuros aparecem zerados nos relatórios até que o usuário visite aqueles meses na aba **Lançamentos**.
  - **Correção proposta:** Ancorar a data/fatura na última ocorrência que representa a série (ou preservar o dia de `modelo` com cálculo consistente de mês de compra vs. mês de fatura) e garantir materialização das recorrências fixas até o fim do período consultado em `RelatorioServico.obter`.
  - **Teste esperado:** Editar dia de série fixa no 3º mês com `proximos: true` e validar dia/fatura gerados no 25º mês; converter avulso em fixo e consultar `RelatorioServico.obter` diretamente no mês seguinte.

- [ ] **1.6 Encerrar série ao desligar "Despesa/receita fixa" na última ocorrência pré-gerada**
  - **Onde:** `lib/viewmodel/lancamento_form_viewmodel.dart` (`precisaPerguntarEscopo`) e `lib/data/repositorio.dart` (`salvarLancamento`).
  - **Problema:** Na 24ª ocorrência de um fixo (ou em avulso recém-convertido em fixo), `temOcorrenciasPosteriores` retorna `false` porque o 25º mês ainda não está gravado no banco. Ao desligar o switch *"Despesa/receita fixa"*, o diálogo de escopo não aparece (`proximos = false`), registra-se exclusão apenas daquele mês (`proximos: 0`), e o 25º mês continua sendo recriado automaticamente.
  - **Correção proposta:** Sempre perguntar escopo (ou encerrar a série com `proximos: true`) quando `anterior.despesaFixa == true` e a série ainda não estiver encerrada em `recorrencias_excluidas`, mesmo que não haja linhas posteriores já materializadas.
  - **Teste esperado:** Desmarcar *"Despesa/receita fixa"* na 24ª ocorrência escolhendo *"Este e os próximos"* e verificar que visitar o 25º mês não recria o lançamento.

- [ ] **1.7 Cobrir meses vazios ao empurrar data de fixo no cartão cruzando fechamento**
  - **Onde:** `lib/data/repositorio.dart` (`_aplicarNosProximos`, linhas 509–519).
  - **Problema:** Ao mudar `data` com `proximos: true` num cartão com fechamento configurado (sem usar o botão manual de mover fatura), o deslocamento de `dataEfetiva` (`fatura`) pode ser maior que `deslocamento` de `data` (ex.: compra +2 meses, fatura +3 meses). Como `mudouFatura` é `false`, um mês intermediário fica sem registro em `recorrencias_excluidas` e reaparece duplicado.
  - **Correção proposta:** Calcular `deslocamentoEfetivo` sempre por `_indiceMes(novo.dataEfetiva) - _indiceMes(antigo.dataEfetiva)`.
  - **Teste esperado:** Empurrar série fixa de cartão de `10/01` (fatura `02`) para `31/03` (fatura `05`) com `proximos: true` e confirmar que `02`, `03` e `04` permanecem vazios ao serem visitados.

- [ ] **1.8 Detectar duplicidade fora da janela inicial de ±30 dias e melhorar busca de parcelas**
  - **Onde:** `lib/viewmodel/lancamento_form_viewmodel.dart` (`buscarPossivelDuplicidade` / `definirData`), `lib/data/assistente_local.dart`, `lib/data/repositorio.dart` (`listarLancamentos`) e `lib/ui/lancamentos_page.dart`.
  - **Problemas:**
    1. `_recentes` só é carregado na abertura do formulário para `hoje ± 30 dias`; se o usuário mudar a data para > 30 dias atrás/frente, o alerta de duplicidade falha (enquanto `AssistenteLocal.buscarPossivelDuplicidade` via SQLite já existe e não é chamado).
    2. A busca em `listarLancamentos` compara `l.descricao` em vez de `l.descricaoExibicao` (buscar `"2/12"` não encontra a parcela) e `observacao`, além de não repassar/exibir busca ao tocar num cartão filtrado para abrir `CartaoMesPage`.
  - **Correção proposta:** Consultar `AssistenteLocal.buscarPossivelDuplicidade` direto no SQLite ao salvar (removendo a lista `_recentes` em memória) e testar `l.descricaoExibicao` + `l.observacao` no filtro de lançamentos.
  - **Teste esperado:** Criar lançamento há 60 dias, abrir novo formulário, alterar data para 60 dias atrás com mesma descrição/valor e confirmar alerta de duplicidade; buscar `"2/3"` em `listarLancamentos` e encontrar a 2ª parcela.

---

## Pacote 2 — Segurança, Privacidade e Integridade de Backup

- [ ] **2.1 Desativar Auto Backup automático na nuvem do Android (`allowBackup="false"`)**
  - **Onde:** `android/app/src/main/AndroidManifest.xml`.
  - **Problema:** Sem `android:allowBackup="false"`, o Android assume `true` e pode enviar automaticamente `contas.db` (sem criptografia) para o Google Drive, contradizendo a `docs/politica-de-privacidade.html` (*offline-first*, sem transmissão automática de dados financeiros).
  - **Correção proposta:** Definir `android:allowBackup="false"` e `android:fullBackupContent="false"` na tag `<application>`.
  - **Validação:** Inspecionar `AndroidManifest.xml` mesclado no build release.

- [ ] **2.2 Ocultar dados financeiros no App Switcher (Recentes) com Biometria ativa**
  - **Onde:** `lib/ui/bloqueio.dart` e `lib/seguranca.dart`.
  - **Problema:** `_bloqueado` só passa a `true` em `aoVoltar()` (`AppLifecycleState.resumed`). Quando o app vai para `inactive`/`paused`, a tela aberta continua renderizada e o Android grava a miniatura com saldos e lançamentos no carrossel de apps recentes.
  - **Correção proposta:** Exibir uma camada opaca neutra (sem disparar prompt biométrico antes do `resumed`) assim que o estado entrar em `inactive` ou `paused` quando `seguranca.ativo == true` (e opcionalmente habilitar `FLAG_SECURE` via `MethodChannel` enquanto a biometria estiver ativa).
  - **Teste esperado:** Teste de widget em `test/seguranca_test.dart` simulando transição para `inactive`/`paused` e verificando que o conteúdo filho fica oculto antes mesmo do `resumed`.

- [ ] **2.3 Limpar arquivos temporários após compartilhamento de backup e leitura OCR**
  - **Onde:** `lib/ui/backup_page.dart` (`_compartilhar`) e `lib/data/leitor_comprovante_nativo.dart` (`lerTexto`, `recuperarTextoPendente`).
  - **Problema:** JSONs completos de backup gravados em `getTemporaryDirectory()` para `SharePlus` e cópias de fotos geradas pelo `image_picker` permanecem indefinidamente no diretório de cache do app.
  - **Correção proposta:** Remover arquivos temporários antigos `backup-contas-*.json` antes/depois do compartilhamento e excluir o arquivo temporário da foto no bloco `finally` após o OCR do ML Kit.
  - **Validação:** Teste unitário/verificação garantindo limpeza de temporários.

- [ ] **2.4 Validar domínio e evitar colisão de categorias homônimas em `BackupServico`**
  - **Onde:** `lib/data/backup.dart` (`exportar`, `restaurar`).
  - **Problemas:**
    1. Categorias são indexadas apenas por `nome`: subcategorias com mesmo nome em pais diferentes (ex.: `Carro > Manutenção` e `Casa > Manutenção`) ou categorias de tipos distintos com mesmo nome colidem na restauração, reatribuindo lançamentos à categoria errada.
    2. Apenas `jsonDecode` tem `try/catch`; campos com tipos inesperados ou valores inválidos (`valor <= 0`, `diaFechamento` fora de `1..31`, `tipo` desconhecido, lançamento sem conta nem cartão) geram `TypeError`/`StateError` crus ou corrompem o banco.
  - **Correção proposta:**
    - Exportar também campos opcionais `categoriaTipo` e `categoriaPaiNome` no lançamento (mantendo `categoriaNome` para retrocompatibilidade com backups antigos) e usar chave composta `(tipo, paiNome, nome)` ao restaurar.
    - Validar tipos e faixas de domínio convertendo qualquer erro estrutural em `RegraNegocioException('Arquivo de backup inválido ou corrompido.')` antes de confirmar a transação.
  - **Teste esperado:** Exportar e restaurar duas subcategorias `"Manutenção"` sob pais distintos preservando os vínculos; rejeitar JSON com `diaFechamento: 45`, `valor: -10` ou `tipo: "Invalido"` com `RegraNegocioException` e rollback intacto.

- [ ] **2.5 Proteger assinatura `release` contra uso acidental de chave `debug` em publicação**
  - **Onde:** `android/app/build.gradle.kts`.
  - **Problema:** Quando `android/key.properties` não existe, o build `release` usa silenciosamente `signingConfigs.getByName("debug")`.
  - **Correção proposta:** Exigir uma flag explícita (ex.: `-PallowDebugSignRelease=true`) para permitir fallback `debug` em builds locais do AppServer/F-Droid, falhando de forma clara em builds `release`/`bundleRelease` padrão quando `key.properties` estiver ausente.

---

## Pacote 3 — Otimizações de Desempenho e Build

- [ ] **3.1 Criar índice SQLite para `COALESCE(fatura, data)` e `recorrencias_excluidas`**
  - **Onde:** `lib/data/banco.dart` (nova migração v6 + `criarEsquema`).
  - **Problema:** `ix_lanc_data` em `lancamentos(data)` não é usado pelas queries com `WHERE COALESCE(fatura, data) >= ? AND COALESCE(fatura, data) < ?`, forçando varredura completa da tabela em resumos, listagens, faturas e relatórios.
  - **Correção proposta:** Adicionar `CREATE INDEX IF NOT EXISTS ix_lanc_data_efetiva ON lancamentos(COALESCE(fatura, data))` e `CREATE INDEX IF NOT EXISTS ix_rec_excl_serie_mes ON recorrencias_excluidas(serie, mes)`.
  - **Teste esperado:** Teste de migração v5 → v6 verificando criação dos índices e `EXPLAIN QUERY PLAN` utilizando `ix_lanc_data_efetiva`.

- [ ] **3.2 Evitar recargas redundantes no `IndexedStack` e cachear garantia de recorrências**
  - **Onde:** `lib/data/repositorio.dart`, `lib/main.dart` (`Principal`) e `lib/viewmodel/base_viewmodel.dart`.
  - **Problema:** Como `HomePage`, `LancamentosPage` e `RelatoriosPage` ficam montadas juntas no `IndexedStack`, qualquer `app.notificar()` dispara recarga simultânea das 3 abas (e `HomeViewModel` executa 5 transações seguidas em `garantirRecorrenciasFixasNoMes`).
  - **Correção proposta:**
    - Memorizar em `Repositorio` o maior `_indiceMes` já verificado por `garantirRecorrenciasFixasNoMes`, invalidando o cache apenas quando lançamentos fixos, exclusões ou restaurações ocorrerem.
    - Marcar ViewModels de abas inativas como "pendentes de atualização" e recarregar apenas a aba visível imediatamente (atualizando as demais quando o usuário trocar de aba).

- [ ] **3.3 Filtrar busca de lançamentos em memória e aplicar debounce na sugestão do formulário**
  - **Onde:** `lib/viewmodel/lancamentos_viewmodel.dart` e `lib/viewmodel/lancamento_form_viewmodel.dart`.
  - **Problema:** Cada tecla digitada na busca de `LancamentosPage` refaz todas as queries SQLite do mês; cada tecla na descrição do formulário dispara `SELECT ... LIKE '%termo%'` sem debounce nem controle de concorrência.
  - **Correção proposta:** Manter a lista bruta do mês em `LancamentosViewModel` e aplicar `definirFiltro` em memória instantaneamente; adicionar debounce de `200 ms` e descarte de respostas antigas em `atualizarSugestao`.

- [ ] **3.4 Usar `Batch` do SQLite em gravações em lote**
  - **Onde:** `lib/data/repositorio.dart` (`salvarLancamento` para parcelas/fixos, `pagarFaturaDoMes`, `marcarPendentes`, `garantirRecorrenciasFixasNoMes`) e `lib/data/backup.dart` (`restaurar`).
  - **Correção proposta:** Substituir loops de `await txn.insert` / `await txn.update` por `final batch = txn.batch(); ... await batch.commit(noResult: true);`.

- [ ] **3.5 Revisar flags de otimização no build Android `release`**
  - **Onde:** `android/app/build.gradle.kts` e `android/gradle.properties`.
  - **Observação:** Avaliar ativação explícita de `isMinifyEnabled = true` e `isShrinkResources = true` no `release` (validando compatibilidade com ML Kit, `llamadart` e extração de ícone do `fdroidserver`).

---

## Pacote 4 — Ampliação da Cobertura de Testes

Arquivos atualmente com baixa ou nenhuma cobertura em `coverage/lcov.info`:

- [ ] **4.1 Formulário de Lançamentos (`63,4%` UI / `64,4%` VM)**
  - Cobrir em `test/lancamento_form_test.dart`: troca Despesa ↔ Receita, alerta e confirmação de possível duplicidade, preenchimento rápido (`✨`), leitura/pré-preenchimento de cupom com `LeitorComprovante` simulado, edição com itens arquivados e reset completo do *"Salvar e criar outra"*.
- [ ] **4.2 ViewModels sem testes dedicados (`0%`)**
  - Expandir `test/viewmodels_test.dart` para cobrir `HomeViewModel`, `CartoesViewModel`, `CategoriasViewModel`, `BackupViewModel` e `PerfilViewModel`.
- [ ] **4.3 Telas de Cadastro e Backup (`~1%`)**
  - Criar testes de widget enxutos para `CartoesPage` (validação do par fechamento/vencimento `1..31`), `CategoriasPage` (criação de subcategoria, arquivar/reativar e bloqueio de exclusão de padrão) e `BackupPage` (fluxo de confirmação de restauração e exibição de erro/atraso do backup automático).
- [ ] **4.4 Repositório (`83,8%`)**
  - Cobrir `reativarCategoria` (bloqueio quando categoria pai está arquivada), `excluirCategoria` com subcategorias vinculadas e `formaPagamentoDespesaPreferida` (empate conta vs. cartão e descarte de origem arquivada).
