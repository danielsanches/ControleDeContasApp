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
