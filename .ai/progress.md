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

## 2026-10-31 — Gasto de cartao pela fatura (banco v4) e base nos relatorios
- Decisao: compra de cartao guarda o vencimento da fatura (`fatura`); totais, lista, resumo, relatorios e "Pagar fatura" contam por `COALESCE(fatura, data)`. Cartao sem dia de fechamento/vencimento mantem o comportamento antigo (data da compra). Alternativa descartada: manter so data da compra (saldo ficava negativo = fatura em aberto).
- Calculo: compra ate o dia de fechamento entra na fatura do mes; vencimento no mesmo mes se vence > fecha, senao no seguinte (`faturaDe`). Editar mantem a fatura quando cartao e data nao mudam (preserva a importada). Recorrencia fixa desloca data e fatura juntas (evita duplicatas).
- Backup versao 1 com campos opcionais `fatura` (data) e `diaFechamento`/`diaVencimento`; backups antigos continuam validos.
- Conversor da planilha: grava a fatura de cada compra; pagamento de fatura reconhecido pela descricao (cartao + mes): igual ao detalhado = ignorado; valor diferente = mantida so a diferenca como "Ajuste da fatura".
- Validacao com a planilha: 46 de 60 meses (2023-2027) batem com a aba da conta; out/2026 fecha em 0,00 e saldo anterior = 0,00. Os 14 meses restantes (nov/2026 a dez/2027) divergem so por faturas futuras do Ourocard que a conta da origem ainda nao lista.
- Relatorios: opcao "Gastos de cartao com base na data da fatura / data da compra" (como no app de origem), salva em `preferencias`. "Data da parcela" nao existe: cada parcela ja e um lancamento com a propria data.
- Pendencias / proximo passo:
  - Usuario precisa restaurar o novo `backup_importacao.json` (substitui os dados) e preencher fechamento/vencimento dos cartoes em Mais > Cartoes (Ourocard: fecha 30, vence 10).
  - Mudar o fechamento/vencimento nao recalcula compras ja lancadas (vale para novas).
  - Resumo/lista nao tem a opcao fatura x compra (so os relatorios).

## 2026-10-31 — Subcategorias na importacao do xls
- Conversor agrupa categorias soltas em grupos: Carro (por palavras-chave) e Alimentacao, Casa, Lazer e hobbies, Saude, Educacao (por nome exato, em SUBS). A planilha nao traz hierarquia; o agrupamento e palpite pelos nomes, aprovado pelo usuario.
- Validado: 51 categorias, 29 subcategorias, todos os pais existem; valores dos lancamentos inalterados (so muda a categoria pai).
- Pendencias: "Financiamento" ficou solto (ambiguo); receitas sem grupos; conversor ainda nao commitado (staged).

## 2026-10-31 — Editar "este e os proximos" (fixos e parcelados)
- Ao editar lancamento fixo/parcelado com ocorrencias seguintes, o formulario pergunta: apenas este / este e os proximos / cancelar. `salvarLancamento(proximos:)` propaga descricao, conta/cartao, categoria e observacao (valor so nos fixos); datas, numeracao das parcelas e situacao (pago) ficam.
- Parcelas: valor nao propaga (a ultima parcela absorve arredondamento). Ocorrencias achadas por chave (fixos) ou sufixo "(n/total)" + mesma origem (parcelas).
- Validado: 3 testes novos (45 passando), analyze limpo. Nao testado em aparelho. Nao commitado.

## 2026-10-31 — Lista de lancamentos em ordem crescente de data
- A consulta mensal (telas Lancamentos e detalhe da fatura) passou a `data ASC, id ASC`, a pedido do usuario. Reverter: voltar para DESC em repositorio.dart.

## 2026-10-31 — Backup automatico semanal em pasta (Android)
- Em Backup e restauracao (so Android): usuario escolhe pasta via SAF (pode ser pasta sincronizada do Drive/OneDrive), liga o backup semanal, ve "ultimo backup" e aviso de atraso (>9 dias) ou erro; "Fazer backup agora" e "Desligar". Guarda os 8 mais recentes (contas-simples-AAAA-MM-DD.json), sem tocar em outros arquivos da pasta.
- Agendamento: workmanager (periodico 7 dias, sem hora exata) + garantia ao abrir o app (backup se ultimo >= 6 dias). Pacotes: saf_util, saf_stream, workmanager. saf_stream usa dart:ffi, entao o acesso SAF fica atras de import condicional (destino_plataforma.dart) para nao quebrar a web.
- Validado: 5 testes com destino falso (50 passando), analyze limpo, builds APK e web ok. NAO testado em aparelho: permissao persistente da pasta, gravacao em pasta do Drive/OneDrive e execucao da tarefa em segundo plano (fabricantes podem adiar).
- Backup continua sem criptografia (JSON); nao commitado.

## 2026-11-06 — Dialogo "este e os proximos" sumia em fixo com valor alterado
- Causa: a chave da serie de fixos incluia o valor; editar um mes "apenas este" mudando o valor tirava o item da serie (sem dialogo ao reeditar) e `garantirRecorrenciasFixasNoMes` passava a duplicar esse item nos meses visitados.
- Correcao: `_chaveRecorrencia` sem o valor (tipo, descricao, conta/cartao, categoria). Mudar a descricao "apenas este" ainda quebra a serie (sem id de serie no banco).
- Lancamentos vindos do conversor xls entram com despesaFixa=false, entao nunca mostram o dialogo.
- Validado: teste novo (53 passando), analyze limpo. Nao testado em aparelho.

## 2026-11-06 — Excluir "apenas este / este e os proximos"
- Excluir fixo (sempre) ou parcela com parcelas seguintes pergunta o alcance, como na edicao (dialogo comum `perguntarEscopo` em util.dart).
- Banco v5: tabela `recorrencias_excluidas` (serie: tipo, descricao em minusculas, conta, cartao, categoria + mes 'AAAA-MM' + proximos). `garantirRecorrenciasFixasNoMes` nao recria mes excluido nem serie encerrada (antes, mes excluido voltava ao abrir o mes).
- Editar "este e os proximos" que muda a serie: a antiga e encerrada no mes editado (evita duplicar) e as exclusoes seguintes passam para a nova.
- Backup exporta/restaura `recorrenciasExcluidas` (por nomes de conta/cartao/categoria).
- Pendente: editar "apenas este" mudando descricao/categoria/origem de um fixo ainda cria serie nova (item avulso vira fixo proprio e pode gerar meses seguintes).
- Validado: 6 testes novos (59 passando), analyze limpo. Nao testado em aparelho; nao commitado.

## 2026-11-06 — Serie e numero da parcela em campos proprios (banco v5)
- `lancamentos` ganhou `serie` (id da serie de um fixo ou de uma compra parcelada) e `parcela` (numero; `parcelas` segue sendo o total). A descricao fica limpa ("Teste"); a tela mostra a etiqueta "2/12" e `descricaoExibicao` ("Teste (2/12)") em relatorio, menu e confirmacao de exclusao. O formulario mostra "Parcela 2 de 12".
- "Este e os proximos" (editar/excluir) e a geracao mensal de fixos usam a serie, nao mais descricao/origem/categoria: editar qualquer campo "apenas este" mantem o item na serie e nao gera duplicatas. Geracao de mes novo: datas da 1a ocorrencia, demais campos da mais recente.
- `recorrencias_excluidas` passou a ser (serie, mes, proximos); substitui a versao por campos da entrada anterior (nunca saiu em APK).
- Migracao v5 (`Banco.atribuirSeries`): tira "(n/total)" da descricao; fixos agrupados por tipo+descricao+origem+categoria; parcelas tambem por total e mes da 1a parcela (compras iguais em meses diferentes ficam separadas). Parcela sem sufixo fica avulsa.
- Backup: descricao sai com "(n/total)" (compativel com sistema web e conversor) + `serie`; restauracao sem `serie` passa por `atribuirSeries`.
- Validado: 62 testes, analyze limpo. Nao testado em aparelho com dados reais; nao commitado.

## 2026-11-06 — "Este e os proximos" leva qualquer campo alterado
- `_aplicarNosProximos`: so os campos que mudaram nesta edicao vao para as seguintes (descricao, valor — inclusive nas parcelas —, tipo, conta/cartao, categoria, observacao, data). "Pago" fica so no lancamento editado, a pedido do usuario. O que nao mudou fica como esta em cada ocorrencia (ex.: mes com valor proprio).
- Data: as seguintes recebem o novo dia (limitado ao fim do mes) e o mesmo deslocamento de meses; fatura recalculada.
- Desligar "fixa" + "este e os proximos": exclui as seguintes e encerra a serie. Fixo que sai da serie ou muda de mes ("apenas este") registra o mes de origem como excluido, para nao ser recriado.
- O dialogo ja aparecia para qualquer alteracao quando ha ocorrencias seguintes (nao depende do campo).
- Validado: 4 testes novos (66 passando), analyze limpo. Nao testado em aparelho; nao commitado.

## 2026-12-01 — Ajustes no formulario de lancamentos (Pago, fatura do cartao e icones de categoria)
- Em `LancamentoFormPage`, o switch de confirmacao (`Pago` / `Recebido`) passa a iniciar como `false` em novos lancamentos (inclusive apos "Salvar e criar outra"), mantendo o valor salvo na edicao.
- Ao selecionar cartao de credito em "Pago com", o campo exibe em `helperText` o mes e vencimento da fatura em que a compra sera lancada (`faturaDe`, ou `fatura` ja gravada se cartao e data nao mudarem).
- O seletor de categorias passa a renderizar `IconeCategoria` nas opcoes (com recuo nas subcategorias na lista aberta) e no item selecionado.
- `pubspec.yaml`: `sdk` ajustado de `^3.13.7` para `^3.13.5` para compatibilidade com o Flutter/Dart local (`3.13.5`) sem alterar versoes de pacotes.
- Validado: 3 testes de widget novos em `test/lancamento_form_test.dart` (69 passando), `flutter analyze` limpo. Nao validado em aparelho real.

## 2026-12-01 — Arquitetura MVVM nas telas (ChangeNotifier nativo)
- Decisao: aplicar MVVM pragmatico com `ChangeNotifier` + `ListenableBuilder` nativos (sem novos pacotes), mantendo `lib/models.dart` + `lib/data/` como Model e criando `lib/viewmodel/` (`BaseViewModel` + 10 ViewModels: Home, Lancamentos, CartaoMes, LancamentoForm, Relatorios, Contas, Cartoes, Categorias, Backup, Perfil).
- `RecarregaAoMudar` removido de `lib/ui/componentes.dart` (substituido por `BaseViewModel`). Telas recebem ViewModel opcional no construtor para facilitar testes/injecao.
- Fora do escopo: `MaisPage`, `Bloqueio` e `lancamento_widgets.dart` mantidos como estao (ja usam `app.tema`/`app.seguranca` ou sao componentes compartilhados leves).
- Validado: 5 testes unitarios novos em `test/viewmodels_test.dart` (74 passando no total), `flutter analyze` limpo. Nao validado em aparelho real; nao commitado.

## 2026-12-03 — Preparação para publicação na Google Play Store (.aab assinado)
- Ícones Android regenerados em alta resolução via `dart run flutter_launcher_icons` usando `assets/icon.png` (1024x1024 `#16A34A`) e `assets/android-icon-foreground.png` (1024x1024), além de `assets/play-store-icon.png` (512x512) e `assets/play-store-feature-graphic.png` (1024x500).
- Gerada Upload Keystore PKCS12 local fora do Git (`android/app/upload-keystore.jks` + `android/key.properties`, protegidos em `.gitignore`) e configurada assinatura de `release` em `android/app/build.gradle.kts`.
- Compilado `build/app/outputs/bundle/release/app-release.aab` (`59,32 MB`) via Gradle `bundleRelease` e validada a assinatura com `jarsigner -verify -certs` (`jar verified.`, `CN=Contas Simples`). (Observação: `flutter build appbundle --release` falhou apenas na etapa pós-Gradle por ausência de `cmdline-tools` no Android SDK local, com o `.aab` e `native-debug-symbols.zip` gerados corretamente.)
- Criados `docs/politica-de-privacidade.html` (offline-first, LGPD, pronta para GitHub Pages com `dss.free.apps@gmail.com`) e `docs/PLAY_STORE_CHECKLIST.md`.
- Pendente no lado do usuário: backup seguro da keystore/senhas, commit/push + ativação do GitHub Pages (`/docs`), screenshots e envio na Play Console.
- Unificação para Play Console: substituído `applicationId` por `com.daniel.contassimples` (mantendo `namespace` Kotlin), incrementado `version` para `1.0.0+2` (`versionCode = 2`) e unificada a keystore `android/app/contassimples-upload.jks` (`SHA1: 26:DF:B6:DF:5C:A7:38:4A:5F:78:C7:14:74:2F:FB:69:BA:DA:BE:40`) para substituir o build anterior no mesmo app da loja.


## 2026-12-07 — Novo padrão de cores (Menta Suave & Pastel) e FAB circular
- Substituído o tema verde esmeralda/neon (`#0E9F6E` / `#4ADE80`) em `lib/ui/tema.dart` pela paleta **Menta Suave & Pastel** (inspirada na referência visual escolhida pelo usuário): verde menta suave (`#66B283` claro / `#77C091` escuro), coral suave para despesas (`#E07575` / `#E88383`), âmbar suave para pendentes (`#DCA042` / `#E5B25C`), modo claro limpo (`#F6F9F7`) e modo escuro em carvão neutro (`#232625` / `#2E3230`), com `FaixaDestaque` adaptada ao brilho e sombra discreta.
- Atualizada a lista `coresDisponiveis` em `lib/ui/util.dart` para 16 tons pastéis alegres (mantendo compatibilidade com cores hex já salvas no banco) e os defaults de novos cartões/categorias em `cartoes_page.dart` e `categorias_page.dart`.
- Alterado `floatingActionButtonTheme` para `CircleBorder` e trocado o botão `+ Novo` em `lib/ui/lancamentos_page.dart` para `FloatingActionButton` circular apenas com ícone `+` (alinhado com as demais telas).
- Validado: `flutter analyze` sem issues e `flutter test` com 74 testes passando. Pendente: validação visual em aparelho real; não commitado.
- Build de publicação `1.0.1+3` (`versionCode = 3`): gerado `build/app/outputs/bundle/release/app-release.aab` (`59,37 MB`) e validada assinatura com `jarsigner -verify` (`jar verified.`) e `keytool -printcert` (`SHA1: 26:DF:B6:DF:5C:A7:38:4A:5F:78:C7:14:74:2F:FB:69:BA:DA:BE:40`).

## 2026-12-07 — Assistente local (Fase 1) e trava de RAM (< 4 GB) no Android
- Criada a branch `feat/assistente-local` implementando a Camada 1 do assistente 100% offline (Dart + SQLite, sem novos pacotes) e o preparo de hardware para a Fase 2 (SLM local).
- `MainActivity.kt` + `lib/data/capacidade_dispositivo.dart`: `MethodChannel` (`br.com.contas.contas_simples/dispositivo`) consulta `totalMem`, `availMem`, `freeStorageBytes`, `isLowRamDevice` e `is64Bit`; desabilita automaticamente o switch de IA local avançada em aparelhos com `< 4 GB` (`totalMem < 3,3 GB`), 32-bit, `lowRam`, `< 2 GB` livres ou na web.
- `lib/data/assistente_local.dart`: parser rápido pt-BR (`interpretarTextoRapido`), sugestão silenciosa de categoria/origem pelo histórico SQLite (`sugerirPorDescricao`), detector de possível duplicidade em memória (`listarRecentes` / `acharDuplicidadeEmLista`) e pulso mensal amigável em centavos (`gerarPulsoMensal`).
- UI não intrusiva: botão `✨` na `AppBar` de `LancamentoFormPage` para preenchimento rápido sob demanda + `ActionChip` de sugestão + alerta de duplicidade; card único e dispensável `_CardPulso` na `HomePage`; seção `Assistente` em `MaisPage` com controles de ativação e status de RAM.
- Fora do escopo: integração de engine SLM (LiteRT-LM / Gemini Nano — Fase 2) e entrada por voz/OCR (Fase 3).
- Validado: `flutter analyze` limpo e `flutter test` com 80 testes passando (6 novos em `test/assistente_local_test.dart`). Pendente: validar leitura real do `MethodChannel` de memória em aparelho Android; não commitado.

## 2026-12-07 — Assistente local (Fase 2: motor SLM offline com llamadart + APK)
- Adicionado `llamadart ^0.25.1` e permissão `INTERNET` em `AndroidManifest.xml` (somente para download sob demanda do arquivo `.gguf`), com `minSdk = maxOf(flutter.minSdkVersion, 26)` em `android/app/build.gradle.kts`.
- Criados `lib/data/motor_ia_local.dart`, `motor_ia_nativo.dart`, `motor_ia_web.dart` e `motor_ia_plataforma.dart` (import condicional mantendo compatibilidade Web). O motor nativo baixa `Qwen 2.5 0.5B Instruct Q4_K_M` (~490 MB, Apache 2.0 sem token) via `HttpClient` com progresso, cancelamento e escrita atômica (`.part`), e descarrega o modelo da RAM após 2 min de ociosidade ou via `WidgetsBindingObserver` (`paused` / `didHaveMemoryPressure`) em `lib/main.dart`.
- `AssistenteLocal`: adicionados `explicarMes` (botão "Explicar meu mês" em `lib/ui/relatorios_page.dart`, com fallback determinístico exato em centavos) e `interpretarTextoInteligente` (refinamento JSON opcional no preenchimento rápido).
- `lib/ui/mais_page.dart`: painel de gerenciamento do modelo offline (baixar, barra de progresso, cancelar, apagar) exibido apenas em aparelhos elegíveis (>= 4 GB RAM) quando o switch está ativo.
- Validado: `flutter analyze` limpo, `flutter test` com 82/82 testes passando, APK gerado em `build/app/outputs/flutter-apk/app-release.apk` (247,5 MB fat APK; usar `--split-per-abi` ou `.aab` reduz por ABI). Pendente: testar download e inferência real em aparelho Android físico; não commitado.

## 2026-12-07 — Auxílio do assistente em Cartões e Categorias
- `AssistenteLocal`: adicionados `previaVencimentoCartao`, `explicarCartoes` (explica fechamento/vencimento/melhor dia de compra com exemplo real dos cartões cadastrados) e `analisarCategorias` (explica organização de categorias/subcategorias e sugere até 4 categorias ausentes com ícone e cor pastel). Ambos usam o motor SLM local quando ativo e baixado, com fallback determinístico offline.
- `lib/ui/cartoes_page.dart`: botão `✨` na `AppBar` abre explicação de fechamento/vencimento em `BottomSheet`, e o diálogo Novo/Editar cartão exibe prévia instantânea ao preencher "Fecha dia" e "Vence dia".
- `lib/ui/categorias_page.dart`: botão `✨` na `AppBar` abre análise e sugestões com criação em 1 toque (`Adicionar`).
- Validado: `flutter analyze` limpo e `flutter test` com 84/84 testes passando (2 novos em `test/assistente_local_test.dart`). Pendente: regerar APK se o usuário quiser incluir estas telas no pacote de teste; não commitado.

## 2026-12-07 — Harmonia visual dos botões nas telas de cadastro
- `lib/ui/tema.dart`: padronizados `filledButtonTheme`, `outlinedButtonTheme` e `textButtonTheme` com `minimumSize: Size(0, 48)`, `padding` uniforme (`vertical: 12`), mesma tipografia (`15`, `w600`) e borda do `OutlinedButton` em `esquema.primary.withValues(alpha: 0.45)` para contraste harmônico com o botão primário.
- `lib/ui/lancamento_form_page.dart`: removido o `Padding(vertical: 12)` duplicado dentro do `FilledButton` ("Salvar") que dobrava a altura em relação a "Salvar e criar outra", ajustado o espaço entre eles para `12` e adicionado respiro inferior (`16`). Em `lib/ui/categorias_page.dart`, ajustado o `FilledButton.tonal` ("Adicionar") do bottom sheet para altura compacta (`36`).
- Validado: `flutter analyze` limpo e `flutter test` com 85/85 testes passando (1 teste novo de geometria dos botões em `test/lancamento_form_test.dart`). Pendente: conferência visual em aparelho/navegador; não commitado.

## 2026-12-07 — Filtro por período (De/Até + atalhos) na tela de Relatórios
- `lib/models.dart` e `lib/data/relatorio.dart`: adicionados `dataInicio`/`dataFim` (inclusivos) em `RelFiltros`; `RelatorioServico.obter` filtra o intervalo personalizado e adapta a evolução (diária com `dd/MM` e mensal com os meses do intervalo quando cruza mais de um mês), mantendo o comportamento mensal padrão quando não há período ativo.
- `lib/viewmodel/relatorios_viewmodel.dart` e `lib/ui/relatorios_page.dart`: incluída seção **Período** no painel de Filtros com atalhos (`30 dias`, `3 meses`, `6 meses`, `Ano atual`) e campos `De`/`Até`; quando ativo, exibe `_FaixaPeriodo` no topo no lugar do `SeletorMes` com atalho para editar ou limpar (`X`). Botão "Explicar meu mês" fica oculto enquanto um período personalizado está ativo.
- `lib/ui/tema.dart` e `_FiltrosSheet`: adicionado `chipTheme` com raio `14` e paleta menta para alinhar os atalhos de período ao padrão dos botões, ajustado o `TextButton` ("Usar mês") para usar o tema com `VisualDensity.compact` e adicionado `SafeArea` + respiro para os botões **Limpar** e **Aplicar** (`48dp`).
- `android/app/proguard-rules.pro` e `android/app/build.gradle.kts`: adicionadas regras `-dontwarn` para os scripts asiáticos opcionais do `google_mlkit_text_recognition` exigidos pelo R8 no build release.
- Validado: `flutter analyze` limpo, `flutter test` com 90/90 testes passando e APK gerado em `build/app/outputs/flutter-apk/app-release.apk` (277,6 MB). Pendente: instalar/validar visualmente em aparelho Android; não commitado.

## 2026-12-07 — Leitura de cupom e comprovante offline (OCR ML Kit: à vista vs. parcelado)
- Adicionados `google_mlkit_text_recognition ^1.0.3` e `image_picker ^1.2.4` com abstração multiplataforma (`lib/data/leitor_comprovante*.dart`, stub na Web).
- `AssistenteLocal`: adicionada preferência `leituraCupomAtiva` (controlada na tela `Mais > Assistente`) e `interpretarTextoComprovante`, que extrai estabelecimento, valor total em centavos, data, categoria e identifica se o pagamento foi **parcelado** (`Nx`), **crédito à vista** ou **à vista** (Débito/Pix/Dinheiro), selecionando automaticamente cartão ou conta e refinando descrição/categoria via Qwen local quando ativo.
- `LancamentoFormPage`: ícone discreto de scanner (`Icons.document_scanner_outlined`) na `AppBar` permite fotografar cupom ou escolher print da galeria e pré-preenche os campos sem salvar sozinho.
- Validado: `flutter analyze` limpo e `flutter test` com 87/87 testes passando (2 novos testes de cupom parcelado e à vista em `test/assistente_local_test.dart`). Pendente: testar câmera/galeria/OCR em aparelho Android real; não commitado.

## 2026-12-07 — Sugestões de subcategorias no assistente de Categorias
- `AssistenteLocal.analisarCategorias` agora também sugere subcategorias (até 6) para categorias principais já cadastradas (ex.: `Carro` → Combustível, Manutenção, Seguro, IPVA, Estacionamento; além de Casa/Moradia, Alimentação, Saúde, Educação, Lazer e Pets), filtrando as já existentes e herdando `paiId` e cor da categoria pai.
- `CategoriasPage`: painel de ajuda exibe as seções `SUBCATEGORIAS SUGERIDAS` e `CATEGORIAS SUGERIDAS` com criação em 1 toque.
- Validado: `flutter analyze` limpo e `flutter test` com 88/88 testes passando (1 novo teste em `test/assistente_local_test.dart`). Não commitado.

## 2026-12-07 — Correção da leitura de cupom (OCR) em build release Android
- Adicionadas regras `-keep` para `com.google.mlkit.**` e `com.google.android.gms.**` em `android/app/proguard-rules.pro` (evita remoção/ofuscação pelo R8 no APK release).
- Adicionado `catch` com feedback visual de erro em `LancamentoFormPage._lerCupom` e suporte a `ImagePicker.retrieveLostData()` (`recuperarTextoPendente`) para recuperar fotos caso o Android recrie a `Activity` ao retornar da câmera.
- Validado: `flutter analyze` limpo, `flutter test` com 90/90 testes passando e APKs split reconstruídos. Pendente: validar novamente no aparelho físico; não commitado.

## 2026-12-07 — Refinamento do parser de cupom OCR e SafeArea no formulário
- `AssistenteLocal._extrairEstabelecimentoCupom`: ancorado 1–2 linhas acima do `CNPJ` e priorizando termos de razão social/comércio (`LTDA`, `DROGARIA`, `SUPERMERCADO`, etc.), ignorando ruídos curtos/reticências capturados fora do cupom ao fotografar tela.
- `AssistenteLocal._extrairValorCupom`: tolera espaços/pontos do OCR (`240, 00` / `240.00`) e procura até 3 linhas após `VALOR A PAGAR`/`TOTAL` (quando o ML Kit separa colunas em blocos).
- `LancamentoFormPage`: adicionado `SafeArea(top: false)` e margem inferior no `ListView` para o botão `Salvar` não encostar na barra de navegação do Android.
- Validado: `flutter analyze` limpo e `flutter test` com 90/90 testes passando (teste de cupom atualizado simulando ruído externo e colunas separadas). Não commitado.

## 2026-12-07 — Revisão da IA local: correções de prioridade alta
- Cupom OCR: parcelas agora só com contexto explícito e linha a linha (`_extrairParcelasCupom`). Antes "EMITIDA EM 06/12", "ITEM 3" e "2 X 4,99" viravam parcelado no 1º cartão.
- Texto livre do modelo (`explicarMes`, `explicarCartoes`, `analisarCategorias`) passa por `_gerarTextoVerificado`: se citar número que não estava no prompt, cai no resumo determinístico. JSON do modelo lido com `_textoJson` (lista/número não lança mais `TypeError`).
- `MotorIaNativo`: fila exclusiva (`_exclusivo`) para carga, inferência e descarga; `liberarMemoria` (segundo plano/pressão/ociosidade) espera a geração em andamento. Cancelar download não mostra mais erro.
- Download fixado na revisão `9217f5db…` do Hugging Face, com conferência de tamanho (491.400.032 bytes) e SHA-256 calculado em Kotlin (`sha256Arquivo` no canal `dispositivo`, fora da thread principal). Modelo existente com tamanho diferente volta a "não baixado".
- `CapacidadeDispositivo`: espaço livre (`espacoParaBaixar`) deixou de fazer parte de `suportaModeloLocal`; só bloqueia o botão de download. Antes o modelo baixado ficava inacessível e sem "Apagar" quando o espaço caía abaixo de 2 GB.
- Validado: `flutter analyze` limpo, 96/96 testes (6 novos). NÃO testado em aparelho: download real com hash, inferência concorrente e liberação em segundo plano.

## 2026-12-07 — Revisão da IA local: correções de prioridade média
- Entrada rápida (`_escolherValor`): valor explícito (R$, "reais", centavos) > último número que não é quantidade ("2 pizzas 80" → 80; "35 com 2 amigos" → 35) > maior número.
- Cupom: sem o nome do cartão/conta no texto, só escolhe se houver um único; com vários, mantém a forma de pagamento já selecionada e o resumo pede "confira o cartão/conta".
- Sugestão de subcategorias casa palavra inteira do nome do pai ("Casamento" não é "casa"; "Pets/Animais" é pet).
- Relatórios: período dentro de um mês não soma mais os dias antes do "De" na barra mensal; painel de Filtros edita uma cópia (`RelFiltros.copia`) e só grava em Aplicar (`aplicarFiltros`).
- ProGuard: trocado o `-keep`/`-dontwarn` de `com.google.android.gms.**` por `-keep com.google.android.gms.internal.mlkit_vision_**`. Release arm64 compila (R8 ok): 133,7 MB (antes 133,9 MB; o peso vem das libs nativas do llamadart).
- Política de privacidade: nova seção 4 (ML Kit envia diagnóstico/uso ao Google sem imagem/texto, segundo a doc do Google; download do modelo no Hugging Face expõe IP). Seções seguintes renumeradas.
- Validado: `flutter analyze` limpo, 101/101 testes (5 novos). NÃO testado em aparelho: OCR no release com o ProGuard novo, fluxo do cupom com vários cartões.
- Pendências: preencher Data Safety na Play Console (ML Kit: informações do app/dispositivo e diagnóstico, coletados, finalidade "análise"/"diagnóstico", não compartilhados); publicar a política no GitHub Pages; `minSdk 26` e tamanho do `.aab` por ABI; contas de data com `Duration` no relatório (horário de verão, baixa).

## 2026-12-07 — Download do modelo retomável (falha real no aparelho)
- Sintoma no aparelho: "HttpException: Connection closed while receiving data" vindo da CDN do Hugging Face (`us.aws.cdn.hf.co/xet-bridge-us/...`), com a URL assinada inteira na tela. O código não tentava de novo e apagava o que já tinha baixado.
- `MotorIaNativo.baixarModelo`: até 6 tentativas automáticas (espera 3 s × n) continuando do byte salvo no `.part` via `Range: bytes=N-`; redirecionamentos seguidos à mão para reenviar o Range (a CDN usa URL assinada que expira); 45 s sem dados = conexão caída; servidor que ignora o Range (200) recomeça o arquivo. Falha final mantém o `.part`; tamanho/SHA-256 errado apaga e recomeça do zero.
- Mensagem curta sem URL ("A conexão caiu durante o download (N% baixado)..."); log sem a URL assinada. Painel: "Continuar download (N%)" + "Descartar" quando há parcial (inclusive após reabrir o app) e aviso "Mantenha o app aberto até terminar".
- Construtor do motor aceita url/tamanho/sha/pasta/hash/plataforma/espera para testes. `test/motor_ia_download_test.dart` (servidor local que redireciona e derruba a conexão): retomada com Range após o redirect, parcial preservado + mensagem, SHA-256 errado descartado.
- Validado: analyze limpo, 104/104 testes. Pendente: confirmar no aparelho. Limitação: download só roda com o app aberto (sem serviço em primeiro plano); tela apagada/Doze pode derrubar a conexão, mas agora retoma.

## 2026-12-15 — Correção das falhas 1 a 5 (faturas, concorrência, parcelas e saldo anterior)
- Falha 1: adicionada `faturaDeslocada` em `lib/models.dart` e aplicada na criação de parcelas/fixos, em `_aplicarNosProximos` e em `garantirRecorrenciasFixasNoMes` para manter uma única fatura por ciclo mensal mesmo após meses curtos (dias 29–31).
- Falha 2 e 4 (recorrência): `garantirRecorrenciasFixasNoMes` passou a executar leitura, verificação de exclusões/encerramentos e inserção dentro de uma única transação SQLite, preenchendo mês a mês até o mês consultado (mantendo o saldo anterior consistente além dos 24 meses).
- Falha 3: criação de parcelamentos passou a confirmar (`confirmado`) apenas a 1ª parcela.
- Falha 4 (saldo anterior): `ResumoMensal` ganhou `saldoAnteriorPrevisto` (todos os lançamentos anteriores em `Previsto`; apenas confirmados em `saldoAnterior`/`Saldo atual`); saldo inicial das contas mantido fora por decisão do usuário para preservar compatibilidade com dados importados.
- Falha 5: `LancamentoFormViewModel` e `LancamentoFormPage` ocultam/bloqueiam a opção "fixa" em parcelas, com validação defensiva em `Repositorio.salvarLancamento` e filtro em `garantirRecorrenciasFixasNoMes`.
- Validação e pendências: testes de regressão adicionados em `test/fatura_test.dart`, `test/repositorio_test.dart` e `test/lancamento_form_test.dart`, porém `flutter analyze`/`flutter test` não puderam ser executados porque o Flutter SDK não foi encontrado nesta máquina (`D:\dev\flutter` ausente e `flutter` fora do PATH). Ficam pendentes a execução dos testes no ambiente com SDK e a correção das falhas 6 a 9.

## 2026-12-16 — Regra de distribuição do APK release otimizado
- Criado `AGENTS.md` na raiz definindo a regra permanente: ao gerar APK release otimizado (`flutter build apk --release --split-per-abi`), copiar `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` para `D:\GIt\AppServer\data\repo\contas-simples-<versao>.apk` (usando `versionName` de `pubspec.yaml`, sem `+<buildNumber>`).
- Decisão: persistir como regra do projeto em `AGENTS.md`, sem copiar o `app-release.apk` antigo de 06/11/2026.

## 2026-12-16 — Validação da suíte, build release split-per-abi e envio para AppServer
- Validação executada com `D:\Flutter\bin\flutter.bat`: `flutter analyze` sem erros ou warnings (apenas 28 `info` de depreciação de `package:flutter/material.dart` / `GlobalMaterialLocalizations` / `GlobalCupertinoLocalizations` do Flutter > v3.47); `flutter test` com **113/113** testes passando (ajustado `ValueKey` nos widgets do teste em `test/lancamento_form_test.dart` para não reutilizar `State` entre `parcela` e `avulso`).
- `android/app/build.gradle.kts`: adicionado fallback para assinatura `debug` quando `android/key.properties` não existe (uso no F-Droid/AppServer local, sem keystore nesta máquina).
- Instalado NDK `28.2.13676358` em `D:\Android\Sdk` (e Platform 35 / CMake 3.22.1 via Gradle) e compilado com `--release --split-per-abi --android-skip-build-dependency-validation` (AGP atual 9.1.0 vs mínimo 9.1.1 checado pelo plugin Flutter).
- Copiado `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (133.312.744 bytes / ~127,1 MB) para `D:\GIt\AppServer\data\repo\contas-simples-1.0.1.apk`.
- Pendência: corrigir as falhas 6 a 9 quando retomado.

## 2026-12-30 — Compras mais recentes primeiro no detalhe do cartao
- `CartaoMesViewModel.carregar()` passa a ordenar as compras do cartao por `data DESC, id DESC` (dia mais recente no topo; desempate pelo `id` mais recente), mantendo o agrupamento por dia via `agruparPorDia`.
- Decisao: ordenacao feita localmente no `CartaoMesViewModel` para preservar `data ASC, id ASC` em `Repositorio.listarLancamentos` (decisao de 2026-10-31 para a tela geral de Lancamentos).
- Validado: `flutter test test/viewmodels_test.dart test/cartao_lancamentos_test.dart` (7/7 passando); `flutter analyze` sem novos issues (apenas 27 avisos `info` preexistentes de depreciacao de `package:flutter/material.dart` no SDK local); validado no emulador `dev36` (`emulator-5554`) com 4 compras no cartao `Nubank` (exibidas em ordem: 20/12 `Compra recente`, 10/12 `Dia 10 segunda` e `Dia 10 primeira`, 05/12 `Compra antiga`; total R$ 100,00). Pendente: confirmar se a tela geral de Lancamentos tambem deve inverter a ordem; nao validado em aparelho fisico; nao commitado.

## 2026-12-30 — Icone do Contas Simples no F-Droid (1.1.2+6)
- Adicionado `android.enableResourceOptimizations=false` em `android/gradle.properties` para evitar a renomeacao de `res/mipmap-*/ic_launcher.png` pelo AGP (`res/BW.xml`), permitindo que o `fdroidserver` extraia o icone.
- Gerado `contas-simples-1.1.2.apk` (`arm64-v8a`, `versionCode: 2006`, mesma assinatura `CN=Android Debug`) com fallback temporario em `build.gradle.kts` (restaurado apos o build) e publicado em `D:\GIt\AppServer`.
- Validado: `icons/` e `icons-120`..`icons-640` criados (`com.daniel.contassimples.2006.png`), campo `metadata.icon` preenchido em `index-v2.json` e imagem conferida visualmente.
- Pendente: nao commitado (`android/gradle.properties` e `.ai/progress.md`); `pubspec.yaml` permanece em `1.0.1+3`.

## 2026-12-30 — Mover despesa entre faturas (anterior / proxima)
- Sem migracao de banco: reaproveita `lancamentos.fatura` e `COALESCE(fatura, data)`, mantendo a data real da compra (`data`) intacta.
- `deslocarFatura()` em `lib/models.dart`: usa `cartao.diaVencimento` quando configurado (evita deriva apos fevereiro, ex.: 31/01 -> 28/02 -> 31/03); para cartoes sem fechamento/vencimento, desloca `fatura` e volta para `null` ao retornar ao mes da compra.
- `Repositorio.moverParaFatura()` e `desfazerMovimentacaoFatura()`: move a compra (registrando exclusao pontual em `recorrencias_excluidas` se for fixa, evitando duplicacao ao revisitar o mes de origem; undo restaura fatura e limpa a exclusao) e rejeita lancamentos de conta bancaria. `salvarLancamento` ganhou `manterFaturaInformada` (default `false`).
- UI (estilo Organizze): menu ao segurar (`Enviar para fatura anterior` / `Enviar para próxima fatura` com SnackBar e `Desfazer`) e botoes de atalho `Fatura anterior` / `Próxima fatura` no formulario de edicao (`LancamentoFormPage` + `LancamentoFormViewModel`, atualizando `textoMesCartao` ao vivo).
- Validado: 84/84 testes passando (9 novos em `test/mover_fatura_test.dart`, sendo 2 de widget); `flutter analyze` sem novos issues (apenas avisos `info` preexistentes de depreciacao de `package:flutter/material.dart`). Pendente: validar em emulador/aparelho real; nao commitado.
- Correcao apos teste no emulador: `_aplicarNosProximos()` em `lib/data/repositorio.dart` agora tambem propaga o deslocamento manual da fatura (`manterFaturaInformada`) para as parcelas/ocorrencias seguintes via `deslocarFatura()`, mantendo a data de compra de cada uma e ajustando exclusao de meses vazios em fixos quando deslocamento > 1. Teste de regressao adicionado em `test/mover_fatura_test.dart` (18/18 em `mover_fatura_test` + `editar_proximos_test`).


## 2026-12-30 — Redesign visual Sálvia / Jade, fontes offline e novo ícone Obsidiana Glass
- Aplicada a nova identidade **Sálvia / Jade** (claro `#EEF3F3` + cards `#FFFFFF` + primária `#117A72`; escuro Obsidiana `#0B0D0E` + cards matte `#131618` + primária `#148A80`), mantendo ícones e barra inferior neutros (branco no escuro, grafite no claro) e transparência com `BackdropFilter` restrita ao card hero (`FaixaDestaque`) sobre `FundoAuraTopo`.
- Embutidas offline em `assets/fonts/` (registradas em `pubspec.yaml`, sem novos pacotes) as fontes **Outfit** (títulos e valores em destaque via `ValorMoedaDestaque` com centavos suavizados e `FontFeature.tabularFigures()`) e **Plus Jakarta Sans** (interface geral).
- Revisão tela por tela: `HomePage` (cabeçalho limpo, hero translúcido, botões pílula Despesa/Receita), `LancamentosPage` (resumo em vidro fosco, aura no topo), `CartaoMesPage` (hero glass com barra dupla Pago/Pendente e rodapé fechamento/vencimento), `RelatoriosPage` (aura no topo e valores tabulares), `MaisPage` (ícones monocromáticos neutros no lugar de cores soltas), `Componentes` (`IconeCategoria` arredondado, `SeletorIcone` sem cinzas hardcoded), `BloqueioBiometrico` (aura + hero glass), `ContasPage`/`CartoesPage`/`CategoriasPage`/`LancamentoFormPage`/`PerfilPage`/`util.dart` (remoção de `Colors.grey`/`Colors.red` e `OutlineInputBorder` redundantes; default de cor Jade `#148a80`).
- Novo ícone **Jade Sóbrio** gerado em alta resolução (`assets/icon.png` 1024×1024 com gradiente diagonal `#18988D → #0B4C48` e saco de dinheiro geométrico branco puro, `assets/android-icon-foreground.png` 1024×1024 RGBA com safe-zone, `assets/play-store-icon.png` 512×512), `adaptive_icon_background` atualizado para `#117A72` (evita efeito de "bola de sinuca" do brilho circular escuro em ícones redondos do Android) e ícones Android regenerados via `dart run flutter_launcher_icons`.
- Validado: `flutter test` (85/85 passando), `flutter analyze` sem novos erros ou avisos (apenas os 28 avisos `info` preexistentes de `package:flutter/material.dart` no SDK local) e build/instalação no emulador `emulator-5554`. Pendente: aprovação visual final no emulador e commit.


## 2026-12-31 — Auditoria técnica e plano de melhorias/correções
- Executada auditoria completa do app (`flutter analyze` sem warnings/erros; `flutter test --coverage` com 124/124 testes passando e 69,3% de cobertura de linhas).
- Mapeadas falhas de lançamento/relatórios (edição com conta/cartão/categoria arquivados, estado residual em "Salvar e criar outra", omissão de "Sem categoria" nos relatórios, falta de teto em `MoedaFormatter`, bordas de recorrência fixa após 24 meses e colisão de categorias homônimas no backup), pontos de segurança (`allowBackup="false"`, ocultação no App Switcher com biometria, limpeza de temporários e validação em `BackupServico.restaurar`) e otimizações (índice `COALESCE(fatura, data)`, recarga sob demanda no `IndexedStack`, filtro em memória e `Batch` SQLite).
- Pendências consolidadas em checklist priorizado por pacotes em `docs/MELHORIAS_E_CORRECOES.md`.

## 2026-12-31 — Implementação do plano de melhorias e correções
- Implementados os pacotes 1 a 4 de `docs/MELHORIAS_E_CORRECOES.md`: edição com conta/cartão/categoria arquivados, reset completo em "Salvar e criar outra", "Sem categoria" alinhado em Início/Lançamentos/Relatórios, teto de moeda em 11 dígitos, recorrências fixas ancoradas na série com garantia em Relatórios e encerramento na última ocorrência pré-gerada, deslocamento por data efetiva, duplicidade consultada direto no SQLite (transação única) e busca por parcela/observação também no detalhe do cartão.
- Segurança e privacidade: `allowBackup="false"`/`fullBackupContent="false"`, ocultação no App Switcher em `inactive`/`paused` sem prompt biométrico e `FLAG_SECURE` via MethodChannel, limpeza de temporários de backup/OCR, validação de domínio e chave composta `(tipo, pai, nome)` no backup, trava de assinatura `release` com flag `-PallowDebugSignRelease=true`.
- Desempenho e build: banco v6 com índices `ix_lanc_data_efetiva` e `ix_rec_excl_serie_mes`, cache de `garantirRecorrenciasFixasNoMes` por banco (invalidado só em mudanças de fixos/exclusões/restauração), abas inativas com recarga sob demanda, filtro de lançamentos em memória, debounce de 200 ms na sugestão, `Batch` SQLite e `isMinifyEnabled`/`isShrinkResources` no release.
- Validado: `flutter analyze` sem erros/warnings; `flutter test` 155/155; build release split-per-abi com R8/shrink e manifesto mesclado conferido (`allowBackup="false"`, `fullBackupContent="false"`). Pendente: validação em aparelho físico de OCR, backup SAF, FLAG_SECURE e miniatura do App Switcher.

## 2027-01-01 — IA local 2B+: Fase 0 (gates) em andamento na branch `assistente-ia`
- Plano `C:\Users\d-san\.opencode\plan\ia-local-modelos-2b.md` revisado e aprovado com ajustes (smoke de arquitetura no G1, limpeza do legado 0.5B independente do gate de capacidade, sonda de memória injetável no motor, limiares só no catálogo, medição do pior prompt contra contexto 4096).
- G5 FECHADO: `lfs.oid`/tamanho dos dois arquivos novos conferidos na API `/tree`; revisões pinadas são o HEAD atual dos repos; HTTP 206 com `Range` na CDN Xet real nos dois; download completo dos 3 GGUFs em `C:\Users\d-san\AppData\Local\Temp\opencode\modelos-smoke` com SHA-256 local batendo com os pinados.
- G4 FECHADO: Gemma 4 = Apache 2.0 puro (página `gemma_4_license` é o texto Apache sem adendo; Gemma Terms of Use de 01/04/2026 excluem Gemma 4 do apêndice; Prohibited Use Policy não se incorpora). Tier 8 GB liberado sem plano B. Compliance pendente: adicionar aviso "Modelo sob Apache 2.0" com link no painel do modelo (Fase 2, UI).
- G1 FECHADO: smoke de arquitetura 3/3 no emulador `ia-smoke` (AVD x86_64 8 GB; `flutter test integration_test/arquitetura_smoke_test.dart -d emulator-5554`): Qwen2.5 0.5B → "sim", Qwen3.5 2B → "pronto", Gemma 4 E2B QAT → "Pronto", todos com `enableThinking: false`. App release x86_64 instalado no emulador gerou texto com o modelo legado em "Explicar meu mês" (tanto com dado simples quanto com backup real restaurado: valores R$ 2.810,85/26%, R$ 2.000,00/18%, R$ 1.700,00/16% aceitos por `numerosSaoDoContexto`). API 0.39 confirmada: `GenerationParams` tem `temp`, `topP`, `topK`; `send` aceita `enableThinking` e `chatTemplateKwargs`.
- Fase 0 CONCLUÍDA (G1+G4+G5). Descoberta de bug fora do plano durante os testes: backups reais (01/12 e 30/12) eram rejeitados no restore com "Arquivo de backup inválido ou corrompido" porque o validador limitava `parcelas` a 120 e os arquivos têm financiamento com 139 parcelas. Corrigido em `lib/data/backup.dart` (restore aceita `parcelas >= 1`; criação pela UI/repo continua 2–120) com teste de regressão em `test/melhorias_test.dart` (commit `fc425d2`). Backup `backup-contas-20261230-113412.json` restaurado no emulador: 3.007 lançamentos, 3 cartões, 52 categorias, 1 conta.
- Emulador para testes: `ia-smoke` (Android 16 x86_64, 8 GB RAM, serial `emulator-5554`, `adb root` habilitado); app release com `-PallowDebugSignRelease=true`; modelo legado semeado via `adb root` em `/data/data/com.daniel.contassimples/files/modelos_ia/`; backups em `/sdcard/Download/`. Atenção: split APK tem versionCode 4010, APK sem split tem 10 — para atualizar por cima usar `adb install -r -d`.
- Fora do escopo executado até aqui: Fases 1+ (catálogo/tiers, motor parametrizado, UI, token budget) — próximo passo.

## 2027-01-01 — IA local 2B+: Fases 1 e 2 (catálogo por tier e motor parametrizado)
- Fase 1 (`53abf67`): `InfoModeloLocal` virou descritor (id, nome, tamanhoRotulo, arquivo, revisão/URL fixa, tamanho, sha256, ramMinimaBytes, availRamMinimoBytes, armazenamentoMinimoBytes, contextoMaximo 4096, temperatura/topP/topK). Catálogo `catalogo = [qwen35_2b, gemma4_e2b]`; `paraDispositivo` escolhe o maior tier elegível (6 GB → Qwen3.5 2B; 8 GB → Gemma 4 E2B; rejeita lowRam, 32-bit e não-Android); `resumoStatus` deriva o texto de hardware. `CapacidadeDispositivo` só reporta bytes brutos. `AssistenteLocal.modeloLocal`/`suportaModeloLocal` expostos. Testes `test/catalogo_modelo_test.dart` cobrem matriz 4/6/8 GB, limiares inclusivos, lowRam/32-bit/web, espaço mínimo por tier e URL/revisão/contexto.
- Fase 2 (`7bb2769`): `MotorIaLocal.configurarModelo(InfoModeloLocal)` (stub web no-op). `MotorIaNativo` usa arquivo/url/tamanho/sha do descritor configurado, mantendo overrides de construtor para testes. Carrega com `ModelParams(contextSize: 4096)` e `ChatSession(maxContextTokens: 4096)`; params de geração do modelo; `send(enableThinking: false)`. G2: descarta resposta se `resposta.thinking` não vazio ou se `removerBlocoRaciocinio` detectar bloco/tag delimitada remanescente (formatos think e channel/thought; preserva `...` comum). G3: reconsulta RAM disponível antes de `LlamaEngine.load` via sonda injetável (`memoriaDisponivel`, padrão `DetectorCapacidade`); abaixo do piso retorna null. `inicializar()` remove uma vez `qwen2.5-0.5b-instruct-q4_k_m.gguf` e `.part` antes do gate de suporte/capacidade e sem tocar no parcial do modelo novo; `_modelo == null` só limpa. `AssistenteLocal.carregar()` configura o motor com o tier selecionado e sempre chama `inicializar()`; UI exibe modelo do tier, mensagem de troca ("modelo novo e maior"), Wi-Fi com tamanho e espaço mínimo do tier. `test/motor_ia_local_test.dart` cobre G2 e G3 (abaixo/acima do piso); `test/assistente_local_test.dart` cobre 4/6/8 GB, cleanup do legado < 6 GB e preservação do parcial novo, fallback determinístico com resposta descartada.
- Fase 4.1 (`f397333`): `test/motor_ia_download_test.dart` atualizado para descritor configurado (nome do arquivo por modelo, retomada, cancelamento, SHA-256 inválido) — 5/5.
- Validação: `flutter analyze` sem erros/warnings; `flutter test` 174/174 (antes dos testes extras de download, que rodaram 5/5); build release split-per-abi verde com a nova implementação (arm64 101,6 MB / x86_64 102,3 MB / armv7 30,8 MB). No emulador `ia-smoke` (8 GB, base restaurada de 30/12): app selecionou Gemma 4 E2B, apagou o arquivo legado, manteve toggle ligado e preferência, UI mostrou a mensagem de troca e o botão de download habilitado após liberar espaço.
- Validação no emulador com Gemma 4 E2B (8 GB, base restaurada): download real pelo app via CDN Xet iniciou e baixou ~185 MB a ~2,5 MB/s (parcial preservado); para não esperar ~17 min, o `.part` foi completado com o arquivo validado por SHA-256 no host e o app executou tamanho/SHA-256 + rename → estado `pronto`. Inferência: `explicarMes` (R$ 88,14 / R$ 11.058,28 / R$ 10.970,14 / Casa 26% etc.), `explicarCartoes` (inter/Ourocard/BB corretos), `analisarCategorias` (texto + sugestões) e `interpretarTextoInteligente` (Uber → 25,00 → categoria Carro via JSON) gerados 100% offline, sem bloco de thinking e com números aceitos por `numerosSaoDoContexto`. Com o modelo carregado: app TOTAL PSS 2.936.353 KB (~2,8 GiB), RSS 3.071.048 KB (~2,9 GiB), VmHWM 3.074.708 KB, MemAvailable 5.767.328 KB (~5,5 GiB) — piso G3 de 3,5 GB passou com folga.
- Validação do tier 6 GB no emulador (`ia-smoke6`, AVD x86_64 com `hw.ramSize=6144`, MemTotal 6.072.052 kB; base restaurada de 30/12 e Qwen3.5-2B-Q4_K_M.gguf semeado em files/modelos_ia): app selecionou `Qwen3.5 2B • ~1,28 GB`, status "5,8 GB de RAM detectados — elegível para Qwen3.5 2B (~1,28 GB)", preferência herdada do banco restaurado ficou ligada e estado `pronto`. "Explicar meu mês" respondeu em ≤20 s (carga fria + geração) com os valores reais (saldo R$ 88,14 / receitas R$ 11.058,28 / despesas R$ 10.970,14 / Casa 26% / Educação 18% / Financiamento 16%), sem thinking e aceito por `numerosSaoDoContexto`. Com o modelo carregado: TOTAL PSS 1.532.942 KB (~1,5 GiB), RSS 1.665.772 KB (~1,6 GiB), VmHWM 1.673.168 KB, MemAvailable 3.757.996 KB (~3,6 GiB) — piso G3 de 2,0 GB ok.
- Validação complementar no `ia-smoke6` (Qwen3.5 2B): ociosidade — após >2 min sem uso o painel voltou a "Modelo baixado e pronto para uso offline", VmRSS caiu de 1.665.492 KB para 259.652 KB e MemAvailable subiu para 4.086.612 KB; nova pergunta recarregou o modelo em ≤20 s (VmRSS 1.668.692 KB) e respondeu com números aceitos. Cupom OCR: imagem sintética de cupom em `/sdcard/Pictures/cupom.png` selecionada pela galeria → `interpretarTextoComprovante` preencheu "Supermercado bom precoltda", R$ 35,00, data 01/01/2027, conta Daniel, categoria Alimentação. Apagar: botão removeu o arquivo, snackbar "Modelo removido.", estado `naoBaixado` e botão de download habilitado; `.part` de 50 MB semeado fez a UI mostrar "Continuar download (4%)" + "Descartar", e o Descartar apagou o parcial. Qwen3.5 2B e arquivo final recolocados no emulador `ia-smoke6` (pronto) ao final.
- Compliance e build final: `b7d88f8` adiciona `licenca`/`urlLicenca` ao descritor e exibe no rodapé do painel "Modelo sob licença Apache 2.0: <url>" (Qwen → licença do Qwen3.5-2B; Gemma 4 → página gemma_4_license); conferido na UI do `ia-smoke6`. `flutter analyze` sem erros/warnings; `flutter test` 176/176; build release `--split-per-abi` final verde: arm64 106.562.015 B (~101,6 MB), x86_64 107.354.376 B (~102,4 MB), armv7 32.245.110 B (~30,8 MB) em `build/app/outputs/flutter-apk/` (não copiado ao AppServer: versão não muda e não houve pedido de publicação).
- Pendente: download completo pela rede no emulador/aparelho (Range/CDN já coberto por curl + testes; download parcial real de 185 MB no Gemma em ~2,5 MB/s), medir velocidade tokens/s em aparelho físico 6 GB/8 GB (validação física continua pendente).

## 2027-01-01 — IA local: correções dos achados 1–4 do review e limpeza de lint
- `InfoModeloLocal.resumoStatus` agora informa "low-RAM" quando `isLowRamDevice` é a causa (antes dizia "mínimo 6 GB" mesmo com RAM sobrando). A mensagem de troca de modelo só aparece quando `MotorIaLocal.removeuLegado` (novo getter; `MotorIaNativo` marca true quando existia arquivo legado e o removeu; stub web/fake false). Licença em `SelectableText` e URL do Qwen fixada na revisão `15852e8c16360a2fea060d615a32b45270f8a8fc`.
- Testes: preferência `assistente_modelo_local='1'` + modelo novo `naoBaixado` mantém toggle ligado e `iaAvancadaPronta` falso; 4 GB com preferência '1' desliga toggle; `removeuLegado` true/false (legado presente vs. instalação limpa); status low-RAM e `urlLicenca` sem `/main/`.
- Lint: constantes renomeadas para `qwen352b`/`gemma4e2b`, initializing formals no construtor do `MotorIaNativo`, doc comment do smoke test com backticks. `flutter analyze` sem infos novos (restam 30 infos pré-existentes de depreciação do Material); `flutter test` 178/178.
- Fora do escopo (achados 5–6 do review): gate de espaço dentro de `baixarModelo` e registro do bloqueio do G3.

## 2027-01-01 — Perguntas sobre os gastos (consultas determinísticas + IA local opcional)
- Plano `C:\Users\d-san\.opencode\plan\ia-local-perguntas-gastos.md` implementado na branch local `assistente-ia`, sem mudar schema (v6), backup, versão (`1.1.6+10`) nem dependências:
  - Fase 1 (`66c52a1`, `cc15842`): helpers puros de séries fixas e projeção somente leitura `ocorrenciasFixasProjetadas` compartilhada com o materializador; `ConsultasGastos` com as 5 consultas em centavos (gasto por categoria/período, maior parcela, simulação de fatura sustentada em 24 meses, comparação de meses e resumo do mês), todas somente leitura.
  - Fase 2 (`8c26e23`): parser pt-BR `interpretarPerguntaGastos` (5 intenções, desambiguação tipada, "Sem categoria", categoria de receita, meses/valores), serviço `AssistenteGastos` com sugestões de categoria por gasto no período e `resumoMensalDeterministico` extraído de `explicarMes`.
  - Fase 3 (`55883fb`): página "Perguntar aos meus gastos" (campo de pergunta com botão de enviar só ícone ao lado, cartão com texto/tabelas e chips de desambiguação, estado de carregando) e atalho na Home como botão flutuante circular com ícone de brilhos (`auto_awesome`), no mesmo estilo do FAB de Lançamentos.
  - Fase 4 (`17296ef`): IA local opcional só extrai a intenção em JSON (`interpretarIntencaoGastos`, `extrairJsonResposta` público, `maxTokens: 200`), com validação estrita contra catálogo/listas/faixas; o modelo nunca calcula nem redige os números.
  - Correções pós-validação no emulador (`bd760ef`, `51eb819`, `1c489be`): prompt com regras por intenção, ranking do prompt por uso agregado da principal + filhas (a principal `Carro` ficava fora do top 30 por uso próprio), retorno à categoria principal quando a IA devolve uma subcategoria mas a pergunta cita só a principal, e atalho da Home como FAB circular `auto_awesome`.
  - Ajustes de UI após teste no emulador: removida a seção de exemplos/chips; respostas de gasto por categoria/mês e comparação entre meses agora usam tabelas nativas (`TextoRespostaGastos`/`TabelaRespostaGastos`, texto puro mantido como fallback); botão "Perguntar" abaixo do campo substituído por `IconButton.filled` só com ícone `send_rounded` ao lado do campo (fora dele), fechando o teclado ao enviar.
  - Teclado no emulador `ia-smoke`: AVD com `hw.keyboard=yes` e `show_ime_with_hard_keyboard=1` para o teclado físico do PC digitar junto com o teclado virtual (necessário reiniciar/cold boot após mudar o `config.ini`).
- Validado: `flutter analyze` sem erros/warnings (32 infos pré-existentes de depreciação do Material); `flutter test` 226/226; build release `--split-per-abi` (arm64 106.627.831 B / x86_64 107.420.192 B / armv7 32.376.462 B; não copiado ao AppServer).
- Emulador `ia-smoke6` (6 GB, base restaurada com 3.007 lançamentos): as 5 perguntas determinísticas bateram com SQL manual — Carro 6m R$ 9.175,16 (ago/2026..jan/2027), maior parcela HB20x 10/36 R$ 1.700,00 na conta Daniel, simulação de fatura até R$ 1.000 → 8 meses (set/2027 R$ 873,74, considerando a projeção dos fixos), resumo jan/2027 (R$ 88,14 / receitas R$ 11.058,28 / despesas R$ 10.970,14) e comparação nov x dez/2026 (totais iguais nos dois lados e top 5 diferenças: Financiamento, Casa, Alimentação, Investimentos e Sem categoria). SHA-256 do `contas.db` inalterado antes/depois das 5 perguntas.
- IA local: desligada, frase fora do parser cai na ajuda sem chamar o modelo; ligada, mostra "Interpretando com IA local…" com aviso de carga fria e botão desabilitado. JSON real medido nos dois modelos em `ia-smoke6`/`ia-smoke`: Qwen3.5 2B → `{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6}` em 39,9 s (carga fria; segunda chamada "Casa" em 36,1 s); Gemma 4 E2B → JSON com cercas markdown, `Carro`/`meses:6`, em 19,9 s (e `nao_reconhecida` em 1,6 s com modelo carregado). Nenhum truncou com `maxTokens: 200`; a resposta na UI repetiu R$ 9.175,16 e exibiu o aviso "Interpretação feita com IA local".
- Pendente: validação em aparelho físico 6 GB/8 GB (inferência, memória e download completo pela rede no aparelho), variações criativas fora do catálogo continuam dependendo do modelo local (2B pode errar; validação cai em escolha/ajuda) e não há histórico/multi-turno (fora do escopo).

## 2027-01-01 — Perguntas sobre gastos: IA local consulta o banco via SQL somente leitura (substitui o catálogo JSON)
- Motivo: o catálogo fechado de intenções/JSON errava perguntas fora dele (ex.: "em que ano acabo o financiamento do HB20?" caía em `maior_parcela` e respondia errado).
- `lib/data/consulta_sql_gastos.dart`: extração/validação estrita de SQL (uma consulta SELECT/WITH, sem escrita/PRAGMA/ATTACH/recursivo, sem `usuario`/`preferencias`/`sqlite_*`/`pragma_*`), execução em transação sempre revertida (somente leitura), limite de 50 linhas, formatação de moeda/data e descrição de linhas para o modelo.
- `AssistenteLocal.gerarSqlGastos` (prompt com schema, regras e exemplos em pt-BR; `maxTokens: 340`, temperatura 0.1) e `responderComResultadoGastos` (`maxTokens: 160`, temperatura 0.2, números conferidos por `numerosSaoDoContexto`); `MotorIaLocal.gerarTexto` ganhou `temperatura` opcional (override em `MotorIaNativo`) para reduzir a variação do SQL no modelo 2B. Em erro de validação/SQLite tenta corrigir uma vez com a mensagem de erro. `AssistenteGastos` mantém o determinístico para intenções complexas/seguras e, com IA pronta, envia ao SQL o que o parser não reconhece, categoria desconhecida/ambígua ou pergunta com qualificadores ignorados (cartão/conta/ano/período não suportado etc.); resposta = resumo verificado (datas ISO normalizadas para dd/mm/aaaa) + tabela de apoio, com fallback determinístico da tabela se o resumo falhar.
- Removidos o classificador JSON/catálogo (`interpretarIntencaoGastos`, `interpretarJsonGastos`, `_categoriasParaPrompt`, `usoPorCategoriaNosUltimosMeses`).
- UI: estado "Consultando seus gastos com IA local…" e aviso de até ~1 minuto na primeira pergunta (carga do modelo).
- Validado: `flutter analyze` sem erros/warnings (restam infos pré-existentes de depreciação do Material); `flutter test` 237/237; build release `--split-per-abi` verde (armv7 30,9 MB, arm64 101,8 MB, x86_64 102,5 MB; não copiado ao AppServer); no emulador `ia-smoke` com Gemma 4 E2B: pergunta do HB20 → SQL `SELECT MAX(COALESCE(l.fatura, l.data)) AS ultima_parcela ... l.descricao LIKE '%HB20%'` → "Você acaba com o financiamento em 2029. A última parcela está programada para 30/03/2029."; maior gasto dez/2026 → Escola Beatriz e Heloisa R$ 2.300,00; cartão Ourocard dez/2026 → R$ 4.074,69 (confere com SQL manual: 43 lançamentos); "quantos lançamentos" → 3.007; pergunta determinística "Carro 6 meses" continua instantânea sem chamar o motor. Tempo no emulador ~30–40 s por pergunta com IA (SQL ~25–30 s + resumo ~2–5 s). SHA-256 do `contas.db` no emulador permaneceu `93bce952...fcfda` (inalterado).
- Pendente: validação em aparelho físico; o modelo 2B ainda pode gerar SQL incorreto em perguntas muito incomuns (retry único + guardas reduzem; sem IA local continua só determinístico); projeção de fixos futuros não é exposta ao SQL (simulação de fatura permanece no caminho determinístico).

## 2027-01-01 — Perguntas sobre gastos: ano inteiro e divergência com Relatórios
- Corrigido: "quanto gastei com Tecnologia em 2026?" respondia R$ 289,67 (dezembro/2026) porque o modelo copiava o filtro de mês `'2026-12'` dos exemplos do prompt. No parser determinístico, `PerguntaGastos.ano` agora representa ano inteiro (janeiro a dezembro) e `substr(COALESCE(fatura, data), 1, 4) = 'AAAA'`; também aceita `AAAA-MM` (ISO). Pergunta com categoria reconhecida + ano único usa o determinístico (instantâneo); dois anos ou qualificadores extras (cartão, conta, "entre", "até", etc.) continuam indo para o SQL.
- Prompt SQL: regra explícita para ano (`1,4`) x mês (`1,7`) e ordem de exemplo com períodos distintos (2023/2024) para não viciar o literal; aliases fixos `l`/`cat`/`car`/`co` e exemplo combinando categoria + cartão + ano (o modelo estava usando `c` para cartões e somando o cartão inteiro).
- Validado: `flutter test` 238/238; `flutter analyze` sem erros/warnings; emulador `ia-smoke` (Gemma 4 E2B): "quanto gastei com Tecnologia em 2026?" → "Em 2026 você gastou R$ 6.913,65 com Tecnologia." (bate com a tela de Relatórios: R$ 6.913,65, 77 lançamentos); via IA, "quanto gastei com uber em 2026?" → SQL com `substr(...,1,4) = '2026'` → R$ 126,88 (confere com SQL manual); "quanto gastei com Tecnologia no cartão Ourocard em 2026?" → R$ 4.591,09 (confere com SQL manual: 62 lançamentos). Build release `--split-per-abi` final verde (não copiado ao AppServer); SHA-256 do `contas.db` inalterado (`93bce952...fcfda`).
