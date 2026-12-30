import 'package:flutter/material.dart';

import 'tema.dart';
import 'util.dart';

class SeletorMes extends StatelessWidget {
  const SeletorMes({
    super.key,
    required this.ano,
    required this.mes,
    required this.aoMudar,
  });
  final int ano;
  final int mes;
  final void Function(int ano, int mes) aoMudar;

  void _mover(int delta) {
    final d = DateTime(ano, mes + delta, 1);
    aoMudar(d.year, d.month);
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final hoje = DateTime.now();
    final ehAtual = ano == hoje.year && mes == hoje.month;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          IconButton.filledTonal(
            onPressed: () => _mover(-1),
            style: IconButton.styleFrom(
              backgroundColor: esquema.surface,
              foregroundColor: esquema.onSurface,
              side: BorderSide(color: esquema.outlineVariant),
            ),
            icon: const Icon(Icons.chevron_left_rounded),
            tooltip: 'Mês anterior',
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: ehAtual ? null : () => aoMudar(hoje.year, hoje.month),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      nomeMes(mes),
                      style: Tema.estiloDisplay(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: esquema.onSurface,
                      ),
                    ),
                    Text(
                      ehAtual
                          ? '$ano • mês atual'
                          : '$ano • toque para voltar a hoje',
                      style: TextStyle(
                        fontSize: 11,
                        color: esquema.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton.filledTonal(
            onPressed: () => _mover(1),
            style: IconButton.styleFrom(
              backgroundColor: esquema.surface,
              foregroundColor: esquema.onSurface,
              side: BorderSide(color: esquema.outlineVariant),
            ),
            icon: const Icon(Icons.chevron_right_rounded),
            tooltip: 'Próximo mês',
          ),
        ],
      ),
    );
  }
}

class IconeCategoria extends StatelessWidget {
  const IconeCategoria({
    super.key,
    required this.icone,
    required this.cor,
    this.tamanho = 40,
  });
  final String icone;
  final String cor;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final c = corDe(cor);
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(tamanho * 0.30),
      ),
      child: Icon(iconeDe(icone), color: c, size: tamanho * 0.52),
    );
  }
}

class SeletorCor extends StatelessWidget {
  const SeletorCor({
    super.key,
    required this.selecionada,
    required this.aoEscolher,
  });
  final String selecionada;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final hex in coresDisponiveis)
          GestureDetector(
            onTap: () => aoEscolher(hex),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: corDe(hex),
                shape: BoxShape.circle,
                border: Border.all(
                  color: hex.toLowerCase() == selecionada.toLowerCase()
                      ? Theme.of(context).colorScheme.onSurface
                      : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SeletorIcone extends StatelessWidget {
  const SeletorIcone({
    super.key,
    required this.selecionado,
    required this.cor,
    required this.aoEscolher,
  });
  final String selecionado;
  final String cor;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final nome in nomesIcones)
          InkWell(
            onTap: () => aoEscolher(nome),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: nome == selecionado
                    ? corDe(cor).withValues(alpha: 0.18)
                    : null,
                border: Border.all(
                  color: nome == selecionado
                      ? corDe(cor)
                      : esquema.outlineVariant,
                ),
              ),
              child: Icon(
                iconeDe(nome),
                color: nome == selecionado
                    ? corDe(cor)
                    : esquema.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
