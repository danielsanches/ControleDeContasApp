import 'package:flutter/material.dart';

import '../app.dart';
import '../data/motor_ia_local.dart';
import 'tema.dart';
import 'util.dart';

import 'backup_page.dart';
import 'cartoes_page.dart';
import 'categorias_page.dart';
import 'contas_page.dart';
import 'perfil_page.dart';

class MaisPage extends StatelessWidget {
  const MaisPage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(
      IconData icone,
      String titulo,
      String subtitulo,
      Widget destino,
    ) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: context.corFundoIcone,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icone, color: context.corIconeNeutro, size: 21),
      ),
      title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitulo,
        style: TextStyle(fontSize: 12, color: context.corSuave),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: context.corSuave),
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => destino)),
    );

    Widget grupo(String titulo, List<Widget> itens) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: Text(
            titulo.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < itens.length; i++) ...[
                if (i > 0) const Divider(indent: 70),
                itens[i],
              ],
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          grupo('Cadastros', [
            item(
              Icons.category_outlined,
              'Categorias',
              'Organize receitas e despesas',
              const CategoriasPage(),
            ),
            item(
              Icons.account_balance_wallet_outlined,
              'Contas',
              'Onde seu dinheiro fica',
              const ContasPage(),
            ),
            item(
              Icons.credit_card_outlined,
              'Cartões de crédito',
              'Despesas no cartão',
              const CartoesPage(),
            ),
          ]),
          const SizedBox(height: 22),
          grupo('Aparência', [const _SeletorTema()]),
          const SizedBox(height: 22),
          grupo('Assistente', [const _SeletorAssistente()]),
          const SizedBox(height: 22),
          if (app.seguranca.plataformaSuportada) ...[
            grupo('Segurança', [const _SeletorBiometria()]),
            const SizedBox(height: 22),
          ],
          grupo('Dados', [
            item(
              Icons.cloud_sync_outlined,
              'Backup e restauração',
              'Salve ou recupere seus dados',
              const BackupPage(),
            ),
            item(
              Icons.person_outline_rounded,
              'Meu perfil',
              'Nome e e-mail',
              const PerfilPage(),
            ),
          ]),
        ],
      ),
    );
  }
}

class _SeletorTema extends StatelessWidget {
  const _SeletorTema();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: app.tema,
      builder: (context, modo, _) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: context.corFundoIcone,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.brightness_6_outlined,
                    color: context.corIconeNeutro,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tema',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Automático segue o sistema',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_rounded),
                    label: Text('Auto'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_rounded),
                    label: Text('Claro'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_rounded),
                    label: Text('Escuro'),
                  ),
                ],
                selected: {modo},
                onSelectionChanged: (s) => app.definirTema(s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeletorAssistente extends StatelessWidget {
  const _SeletorAssistente();

  @override
  Widget build(BuildContext context) {
    final assistente = app.assistente;
    final cap = assistente.capacidade;
    final modelo = assistente.modeloLocal;

    return Column(
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: assistente.ativo,
          builder: (context, ativo, _) => SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            secondary: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            title: const Text(
              'Dicas e preenchimento rápido',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Sugestões locais pelo seu histórico e resumo discreto na tela inicial',
              style: TextStyle(fontSize: 12),
            ),
            value: ativo,
            onChanged: assistente.definirAtivo,
          ),
        ),
        const Divider(indent: 70),
        ValueListenableBuilder<bool>(
          valueListenable: assistente.leituraCupomAtiva,
          builder: (context, ativoCupom, _) {
            final suportado = assistente.leitorComprovante.suportado;
            return SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
              secondary: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF74BC8C).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.document_scanner_outlined,
                  color: Color(0xFF58A876),
                ),
              ),
              title: const Text(
                'Leitura de cupom e comprovante (OCR)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                suportado
                    ? 'Lê fotos de cupons e identifica pagamento à vista ou parcelado (100% offline)'
                    : 'Disponível apenas no Android',
                style: const TextStyle(fontSize: 12),
              ),
              value: suportado && ativoCupom,
              onChanged: suportado ? assistente.definirLeituraCupomAtiva : null,
            );
          },
        ),
        const Divider(indent: 70),
        ValueListenableBuilder<bool>(
          valueListenable: assistente.modeloLocalAtivo,
          builder: (context, ativo, _) => Column(
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                secondary: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6BAED6).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.memory_rounded,
                    color: Color(0xFF6BAED6),
                  ),
                ),
                title: const Text(
                  'IA local avançada (offline)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  InfoModeloLocal.resumoStatus(cap),
                  style: const TextStyle(fontSize: 12),
                ),
                value: modelo != null && ativo,
                onChanged: modelo != null
                    ? assistente.definirModeloLocalAtivo
                    : null,
              ),
              if (modelo != null && ativo)
                _PainelModeloLocal(
                  motor: assistente.motor,
                  modelo: modelo,
                  podeBaixar:
                      cap.freeStorageBytes >= modelo.armazenamentoMinimoBytes,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PainelModeloLocal extends StatelessWidget {
  const _PainelModeloLocal({
    required this.motor,
    required this.modelo,
    required this.podeBaixar,
  });
  final MotorIaLocal motor;
  final InfoModeloLocal modelo;

  /// Espaço livre suficiente para baixar (não impede usar nem apagar um
  /// modelo já baixado).
  final bool podeBaixar;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<EstadoModeloLocal>(
      valueListenable: motor.estado,
      builder: (context, estado, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${modelo.nome} • ${modelo.tamanhoRotulo}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              if (estado == EstadoModeloLocal.baixando)
                ValueListenableBuilder<double>(
                  valueListenable: motor.progressoDownload,
                  builder: (context, prog, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: prog > 0 ? prog : null),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${prog > 0 ? 'Baixando modelo (${(prog * 100).toStringAsFixed(0)}%)...' : 'Conectando para download...'}\n'
                              'Mantenha o app aberto até terminar.',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: motor.cancelarDownload,
                            child: const Text('Cancelar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else if (estado == EstadoModeloLocal.pronto ||
                  estado == EstadoModeloLocal.carregado)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        estado == EstadoModeloLocal.carregado
                            ? 'Modelo baixado e ativo na memória.'
                            : 'Modelo baixado e pronto para uso offline.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await motor.removerModelo();
                        if (context.mounted) {
                          mostrarMensagem(context, 'Modelo removido.');
                        }
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Apagar'),
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (motor.removeuLegado && motor.ultimoErro == null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'O modelo de IA local desta versão é novo e maior '
                          '(${modelo.tamanhoRotulo}). Baixe-o para reativar a '
                          'IA local; o assistente determinístico continua '
                          'funcionando.',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    Text(
                      motor.ultimoErro ??
                          (podeBaixar
                              ? 'Baixe uma única vez pelo Wi-Fi (${modelo.tamanhoRotulo}). Todos os dados permanecem no aparelho.'
                              : 'Espaço livre insuficiente (mínimo '
                                    '${(modelo.armazenamentoMinimoBytes / 1000000000).round()} GB '
                                    'livres para baixar o modelo).'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<double>(
                      valueListenable: motor.progressoDownload,
                      builder: (context, prog, _) {
                        // Download interrompido: retoma do ponto em que parou.
                        final parcial = prog > 0 && prog < 1;
                        return Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: podeBaixar ? motor.baixarModelo : null,
                              icon: const Icon(
                                Icons.download_rounded,
                                size: 18,
                              ),
                              label: Text(
                                parcial
                                    ? 'Continuar download (${(prog * 100).toStringAsFixed(0)}%)'
                                    : 'Baixar modelo offline',
                              ),
                            ),
                            if (parcial)
                              TextButton(
                                onPressed: motor.removerModelo,
                                child: const Text('Descartar'),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              SelectableText(
                'Modelo sob licença ${modelo.licenca}: ${modelo.urlLicenca}',
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SeletorBiometria extends StatelessWidget {
  const _SeletorBiometria();

  Future<void> _alternar(BuildContext context, bool ligar) async {
    final seguranca = app.seguranca;
    final erro = ligar ? await seguranca.ativar() : await seguranca.desativar();
    if (erro != null && context.mounted) {
      mostrarMensagem(context, erro, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app.seguranca,
      builder: (context, _) => SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        secondary: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: context.corFundoIcone,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            Icons.fingerprint_rounded,
            color: context.corIconeNeutro,
            size: 21,
          ),
        ),
        title: const Text(
          'Bloquear com biometria',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: const Text(
          'Pede digital, rosto ou PIN ao abrir o app',
          style: TextStyle(fontSize: 12),
        ),
        value: app.seguranca.ativo,
        onChanged: (v) => _alternar(context, v),
      ),
    );
  }
}
