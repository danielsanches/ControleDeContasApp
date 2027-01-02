import 'package:sqflite/sqflite.dart';

import '../models.dart';

DateTime inicioDoMes(int ano, int mes) => DateTime(ano, mes, 1);

DateTime somarMeses(DateTime d, int meses) {
  final alvo = DateTime(d.year, d.month + meses, 1);
  final dia = d.day.clamp(1, diasNoMes(alvo.year, alvo.month));
  return DateTime(alvo.year, alvo.month, dia);
}

int diasNoMes(int ano, int mes) => DateTime(ano, mes + 1, 0).day;

int indiceMes(DateTime d) => d.year * 12 + d.month - 1;

/// Data no mês de índice [indice] ([indiceMes]), no [dia] (limitado ao último
/// dia do mês).
DateTime dataNoMes(int indice, int dia) {
  final ano = indice ~/ 12;
  final mes = indice % 12 + 1;
  final ultimo = diasNoMes(ano, mes);
  return DateTime(ano, mes, dia < ultimo ? dia : ultimo);
}

String mesIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

T _valorDaSerie<T>(List<Lancamento> grupo, T Function(Lancamento) valor) {
  final ultimo = valor(grupo.last);
  if (grupo.length == 1) return ultimo;
  final anterior = valor(grupo[grupo.length - 2]);
  return ultimo == anterior ? ultimo : anterior;
}

/// Campos que representam a série (ignora edição "apenas este" na última
/// ocorrência).
Lancamento modeloDaSerie(List<Lancamento> grupo) {
  final base = grupo.last.copiar();
  if (grupo.length == 1) return base;
  return base
    ..descricao = _valorDaSerie(grupo, (l) => l.descricao)
    ..valor = _valorDaSerie(grupo, (l) => l.valor)
    ..tipo = _valorDaSerie(grupo, (l) => l.tipo)
    ..contaId = _valorDaSerie(grupo, (l) => l.contaId)
    ..cartaoId = _valorDaSerie(grupo, (l) => l.cartaoId)
    ..categoriaId = _valorDaSerie(grupo, (l) => l.categoriaId)
    ..observacao = _valorDaSerie(grupo, (l) => l.observacao);
}

/// Dia de compra da série. Ignora um dia diferente apenas na última
/// ocorrência (edição "apenas este"), mas entende dias 29..31 limitados ao
/// fim de meses curtos.
int diaCompraDaSerie(List<Lancamento> grupo) {
  final ultimo = grupo.last.data;
  if (grupo.length == 1) return ultimo.day;
  final anterior = grupo[grupo.length - 2].data;
  if (ultimo.day == anterior.day) return ultimo.day;
  final ultimoFim = diasNoMes(ultimo.year, ultimo.month);
  final anteriorFim = diasNoMes(anterior.year, anterior.month);
  if (ultimo.day == ultimoFim && anterior.day > ultimo.day) {
    return anterior.day;
  }
  if (anterior.day == anteriorFim && ultimo.day > anterior.day) {
    return ultimo.day;
  }
  return anterior.day;
}

/// Diferença (em meses) entre a data da compra e a fatura da série.
int? offsetFaturaDaSerie(List<Lancamento> grupo) {
  int? offset(Lancamento l) =>
      l.fatura == null ? null : indiceMes(l.fatura!) - indiceMes(l.data);
  final ultimo = offset(grupo.last);
  if (grupo.length == 1) return ultimo;
  final anterior = offset(grupo[grupo.length - 2]);
  return ultimo == anterior ? ultimo : anterior;
}

int diaFaturaDaSerie(List<Lancamento> grupo, Cartao? cartao) {
  if (cartao?.diaVencimento != null) return cartao!.diaVencimento!;
  final ultimo = grupo.last.fatura?.day;
  if (grupo.length == 1) return ultimo ?? 1;
  final anterior = grupo[grupo.length - 2].fatura?.day;
  return (ultimo == anterior ? ultimo : anterior) ?? 1;
}

/// Ocorrências faltantes de uma série fixa, do início da série até o mês de
/// compra [indiceCompraAte] (inclusive), respeitando os meses já existentes
/// ([mesesExistentes], por compra), as exclusões pontuais ([mesesExcluidos],
/// por data efetiva) e o encerramento da série ([encerramento], por data
/// efetiva). Não grava nada: o materializador usa esta mesma geração.
List<Lancamento> gerarOcorrenciasFixasDaSerie({
  required int serie,
  required List<Lancamento> grupo,
  required Set<String> mesesExistentes,
  required Set<String>? mesesExcluidos,
  required String? encerramento,
  required Map<int, Cartao> cartoes,
  required int indiceCompraAte,
}) {
  if (grupo.isEmpty) return const [];
  final inicioCompraIndice = indiceMes(grupo.first.data);
  if (indiceCompraAte < inicioCompraIndice) return const [];

  final modelo = modeloDaSerie(grupo);
  final diaCompra = diaCompraDaSerie(grupo);
  final cartaoModelo = modelo.cartaoId == null ? null : cartoes[modelo.cartaoId];
  final offsetFatura = offsetFaturaDaSerie(grupo);
  final diaFatura = diaFaturaDaSerie(grupo, cartaoModelo);
  final existentes = {...mesesExistentes};
  final gerados = <Lancamento>[];

  for (var p = inicioCompraIndice; p <= indiceCompraAte; p++) {
    final mesCompra = dataNoMes(p, 1);
    final mesCompraIso = mesIso(mesCompra);
    if (existentes.contains(mesCompraIso)) continue;

    final data = dataNoMes(p, diaCompra);
    DateTime? fatura;
    if (offsetFatura != null) {
      final idxFatura = p + offsetFatura;
      final mesFatura = dataNoMes(idxFatura, 1);
      fatura = DateTime(
        mesFatura.year,
        mesFatura.month,
        diaFatura.clamp(1, diasNoMes(mesFatura.year, mesFatura.month)),
      );
    }
    final mesEfetivoIso = mesIso(fatura ?? data);
    if (encerramento != null && mesEfetivoIso.compareTo(encerramento) >= 0) {
      break;
    }
    if (mesesExcluidos?.contains(mesEfetivoIso) ?? false) continue;

    gerados.add(
      Lancamento(
        descricao: modelo.descricao,
        valor: modelo.valor,
        data: data,
        fatura: fatura,
        tipo: modelo.tipo,
        contaId: modelo.contaId,
        cartaoId: modelo.cartaoId,
        categoriaId: modelo.categoriaId,
        observacao: modelo.observacao,
        confirmado: false,
        despesaFixa: true,
        serie: serie,
      ),
    );
    existentes.add(mesCompraIso);
  }
  return gerados;
}

/// Séries fixas já gravadas e suas regras de exclusão, carregadas uma vez.
class RecorrenciasFixas {
  RecorrenciasFixas({
    required this.grupos,
    required this.cartoes,
    required this.mesesExcluidos,
    required this.encerramentos,
  });

  final Map<int, List<Lancamento>> grupos;
  final Map<int, Cartao> cartoes;
  final Map<int, Set<String>> mesesExcluidos;
  final Map<int, String> encerramentos;

  List<Lancamento> gerarDaSerie(int serie, {required int indiceCompraAte}) {
    final grupo = grupos[serie];
    if (grupo == null) return const [];
    return gerarOcorrenciasFixasDaSerie(
      serie: serie,
      grupo: grupo,
      mesesExistentes: {for (final l in grupo) mesIso(l.data)},
      mesesExcluidos: mesesExcluidos[serie],
      encerramento: encerramentos[serie],
      cartoes: cartoes,
      indiceCompraAte: indiceCompraAte,
    );
  }
}

/// Carrega as séries fixas (mesma base do materializador) sem alterar o banco.
Future<RecorrenciasFixas> carregarRecorrenciasFixas(
  DatabaseExecutor db,
) async {
  final r = await db.query(
    'lancamentos',
    where:
        'despesa_fixa = 1 AND parcela IS NULL AND (parcelas IS NULL OR parcelas <= 1)',
  );
  if (r.isEmpty) {
    return RecorrenciasFixas(
      grupos: const {},
      cartoes: const {},
      mesesExcluidos: const {},
      encerramentos: const {},
    );
  }

  final mesesExcluidos = <int, Set<String>>{};
  final encerramentos = <int, String>{};
  for (final e in await db.query('recorrencias_excluidas')) {
    final serie = e['serie'] as int;
    final mesExcluido = e['mes'] as String;
    if (e['proximos'] == 1) {
      final atual = encerramentos[serie];
      if (atual == null || mesExcluido.compareTo(atual) < 0) {
        encerramentos[serie] = mesExcluido;
      }
    } else {
      mesesExcluidos.putIfAbsent(serie, () => <String>{}).add(mesExcluido);
    }
  }

  final grupos = <int, List<Lancamento>>{};
  for (final l in r.map(Lancamento.deMapa)) {
    if (l.serie != null) grupos.putIfAbsent(l.serie!, () => []).add(l);
  }
  for (final grupo in grupos.values) {
    grupo.sort((a, b) {
      final porData = a.data.compareTo(b.data);
      if (porData != 0) return porData;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
  }

  final cartoes = {
    for (final c in (await db.query('cartoes')).map(Cartao.deMapa)) c.id!: c,
  };
  return RecorrenciasFixas(
    grupos: grupos,
    cartoes: cartoes,
    mesesExcluidos: mesesExcluidos,
    encerramentos: encerramentos,
  );
}

/// Ocorrências faltantes de séries fixas cuja data efetiva (vencimento da
/// fatura ou data da compra) cai em [de, ate). Somente leitura: as ocorrências
/// já gravadas não são repetidas.
Future<List<Lancamento>> ocorrenciasFixasProjetadas(
  DatabaseExecutor db,
  DateTime de,
  DateTime ate,
) async {
  if (!de.isBefore(ate)) return const [];
  final dados = await carregarRecorrenciasFixas(db);
  if (dados.grupos.isEmpty) return const [];

  final ultimoDia = DateTime(ate.year, ate.month, ate.day - 1);
  final indiceUltimoEfetivo = indiceMes(ultimoDia);
  final projetadas = <Lancamento>[];
  for (final serie in dados.grupos.keys) {
    final grupo = dados.grupos[serie]!;
    final offset = offsetFaturaDaSerie(grupo) ?? 0;
    final geradas = dados.gerarDaSerie(
      serie,
      indiceCompraAte: indiceUltimoEfetivo - offset,
    );
    for (final l in geradas) {
      final efetiva = l.dataEfetiva;
      if (!efetiva.isBefore(de) && efetiva.isBefore(ate)) {
        projetadas.add(l);
      }
    }
  }
  return projetadas;
}
