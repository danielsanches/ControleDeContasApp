# Checklist de Publicação na Google Play Store — Contas Simples (Flutter)

Este guia reúne as informações, textos prontos e passos para publicar o aplicativo **Contas Simples** (`com.daniel.contassimples`) na Google Play Console.

---

## 1. Pacote `.aab` assinado (Build Local)

- **Arquivo de saída:** `build/app/outputs/bundle/release/app-release.aab` (`versionCode: 2`, `versionName: 1.0.0`).
- **Assinatura:** `CN=Contas Simples, OU=Mobile, O=Daniel Sanches, L=Brasil, S=Brasil, C=BR` (`alias: contassimples-upload`, `SHA1: 26:DF:B6:DF:5C:A7:38:4A:5F:78:C7:14:74:2F:FB:69:BA:DA:BE:40`, validade 10.000 dias, `jar verified.`).
- **Observação de toolchain:** caso `flutter build appbundle --release` exiba o aviso final `Failed to find cmdline-tools` após `BUILD SUCCESSFUL` do Gradle, o `.aab` e o `native-debug-symbols.zip` já terão sido gerados e assinados normalmente pelo Gradle (para eliminar o aviso, instale *Android SDK Command-line Tools* no SDK Manager).
- **Para gerar novas versões localmente no futuro:** incremente `version` (ex.: `1.0.1+3`) em [`pubspec.yaml`](../pubspec.yaml) e execute na raiz do repositório:
  ```powershell
  $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
  $env:ANDROID_HOME = "C:\Users\dsanches\AppData\Local\Android\sdk"
  flutter build appbundle --release
  ```

> **ALERTA CRÍTICO DE SEGURANÇA (Keystore):** faça backup imediato e seguro (fora deste computador, ex.: cofre de senhas / nuvem privada) dos arquivos **`android/app/contassimples-upload.jks`** e **`android/key.properties`**. Ambos estão ignorados pelo `.gitignore` e **não** vão para o Git. Sem essa chave, será necessário solicitar redefinição de chave de upload à Google Play Console para publicar atualizações.

---

## 2. Publicar a Política de Privacidade no GitHub Pages

A página [politica-de-privacidade.html](./politica-de-privacidade.html) já está configurada com o e-mail `dss.free.apps@gmail.com` e pronta para hospedagem no GitHub Pages:

1. Faça commit e push das alterações para a branch `main` do repositório `danielsanches/ControleDeContasApp`.
2. No GitHub: **Settings → Pages → Build and deployment → Source: Deploy from a branch → Branch: `main` / `/docs` → Save**.
3. Aguarde a publicação e confirme a URL pública:
   `https://danielsanches.github.io/ControleDeContasApp/politica-de-privacidade.html`
4. Informe essa URL no campo **Política de privacidade** na Google Play Console.

---

## 3. Textos Prontos para a Ficha da Loja (pt-BR)

- **Nome do app:** `Contas Simples`
- **Descrição curta (76/80 caracteres):**
  ```text
  Controle financeiro pessoal offline: contas, cartões, faturas e relatórios.
  ```
- **Descrição completa:**
  ```text
  Organize suas finanças pessoais de forma simples, rápida e 100% offline.

  O Contas Simples armazena todos os seus dados diretamente no seu celular, sem precisar criar conta, sem anúncios e sem depender de internet.

  Principais recursos:
  • Contas e saldos: acompanhe suas contas bancárias e carteira em um só lugar.
  • Cartões de crédito: controle compras parceladas, fechamento, vencimento e pagamento de faturas.
  • Lançamentos flexíveis: registre receitas e despesas avulsas, parceladas ou fixas mensais, com deslize rápido para marcar como pago, editar ou excluir.
  • Relatórios claros: visualize gráficos por categoria e subcategoria, evolução mensal/semanal/diária e alterne entre visão por data da compra ou por fatura.
  • Segurança com biometria: proteja o acesso ao app com impressão digital, reconhecimento facial ou PIN do aparelho.
  • Backup sob seu controle: exporte e restaure seus dados em JSON ou configure backup automático semanal na pasta do dispositivo de sua preferência.
  • Tema claro, escuro ou automático conforme o sistema.
  ```
- **Notas da versão (`2 (1.0.0)`):**
  ```text
  <pt-BR>
  Primeira versão do Contas Simples!
  • Controle financeiro pessoal 100% offline.
  • Gestão de contas, cartões de crédito, faturas e lançamentos avulsos, parcelados ou fixos.
  • Relatórios por categoria e evolução mensal.
  • Proteção por biometria/PIN e backup automático ou manual em JSON.
  • Suporte a tema claro, escuro e automático.
  </pt-BR>
  ```

---

## 4. Segurança dos Dados (Data Safety)

Como o aplicativo funciona inteiramente offline em SQLite local e não envia dados para servidores externos:

- **O app coleta ou compartilha algum dos tipos de dados de usuário obrigatórios?**
  - **Não** (o app não coleta nem compartilha dados do usuário com o desenvolvedor ou terceiros).
- **Explicação de apoio:**
  - Os dados financeiros e o perfil opcional (nome e e-mail) são gravados exclusivamente no SQLite local do dispositivo.
  - A biometria é processada apenas pelo sistema operacional Android (`local_auth`).
  - Backups em JSON são salvos/compartilhados somente quando iniciados ou autorizados pelo próprio usuário via Storage Access Framework (SAF).

---

## 5. Checklist na Google Play Console

- [x] **Ícone do app (512 × 512 px, PNG sem transparência):** arquivo pronto em [`assets/play-store-icon.png`](../assets/play-store-icon.png) (enviar na Play Console).
- [x] **Gráfico de recurso / Feature Graphic (1024 × 500 px, PNG sem transparência):** arquivo pronto em [`assets/play-store-feature-graphic.png`](../assets/play-store-feature-graphic.png) (enviar na Play Console).
- [ ] **Capturas de tela (Screenshots):** tirar no mínimo **2 capturas de tela de celular** (recomendado 4 a 8 telas: Início, Lançamentos, Cartões/Fatura, Relatórios).
- [ ] **Classificação indicativa (IARC):** preencher questionário (tendência: **Livre**).
- [ ] **Público-alvo:** selecionar faixa etária adequada (ex.: **18 anos ou mais**, evitando exigências adicionais da Política de Famílias).
- [ ] **Declaração de Apps de Finanças:** informar que é exclusivamente controle financeiro pessoal offline.
- [ ] **Acesso ao app (App Access):** todas as funcionalidades disponíveis sem login.
- [ ] **Anúncios:** marcar **Não, meu app não contém anúncios**.
- [ ] **Contas pessoais novas na Play Console (se aplicável):** exige teste fechado com pelo menos 12 testadores por 14 dias contínuos antes de ir para Produção.
