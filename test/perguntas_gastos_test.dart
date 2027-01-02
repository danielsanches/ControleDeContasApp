import 'package:contas_simples/data/assistente_gastos.dart';
import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/perguntas_gastos.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Categoria _cat(
  int id,
  String nome, {
  TipoCategoria tipo = TipoCategoria.despesa,
  int? paiId,
}) => Categoria(id: id, nome: nome, tipo: tipo, paiId: paiId);

final _catsPadrao = <Categoria>[
  _cat(1, 'Alimentação'),
  _cat(2, 'Carro'),
  _cat(3, 'Casa'),
  _cat(4, 'Lazer', paiId: 2),
  _cat(5, 'Manutenção', paiId: 2),
  _cat(6, 'Manutenção', paiId: 3),
  _cat(7, 'Salário', tipo: TipoCategoria.receita),
];

final _cartoesPadrao = <Cartao>[
  Cartao(id: 10, nome: 'Nubank'),
  Cartao(id: 11, nome: 'Inter'),
];

InterpretacaoPergunta _interpretar(
  String texto, {
  DateTime? hoje,
  List<Categoria>? categorias,
  List<Cartao>? cartoes,
}) => interpretarPerguntaGastos(
  texto,
  categorias: categorias ?? _catsPadrao,
  cartoes: cartoes ?? _cartoesPadrao,
  hoje: hoje ?? DateTime(2027, 1, 15),
);

PerguntaGastos _reconhecida(InterpretacaoPergunta i) {
  expect(i, isA<InterpretacaoReconhecida>(), reason: '$i');
  return (i as InterpretacaoReconhecida).pergunta;
}

Future<(Database, Repositorio, AssistenteGastos)> _abrirServico() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 6,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Teste');
      },
    ),
  );
  final repo = Repositorio(db);
  return (db, repo, AssistenteGastos(repo, AssistenteLocal(repo)));
}

Future<void> _add(
  Repositorio repo, {
  required String descricao,
  required int valor,
  required DateTime data,
  TipoLancamento tipo = TipoLancamento.despesa,
  int? contaId,
  int? cartaoId,
  int? categoriaId,
  bool despesaFixa = false,
  int? parcelas,
}) => repo.salvarLancamento(
  Lancamento(
    descricao: descricao,
    valor: valor,
    data: data,
    tipo: tipo,
    contaId: cartaoId == null ? contaId : null,
    cartaoId: cartaoId,
    categoriaId: categoriaId,
    despesaFixa: despesaFixa,
    parcelas: parcelas,
  ),
);

Future<Categoria> _categoriaRepo(
  Repositorio repo,
  String nome, {
  int? paiId,
}) async {
  await repo.salvarCategoria(
    Categoria(nome: nome, tipo: TipoCategoria.despesa, paiId: paiId),
  );
  final todas = await repo.listarTodasCategorias();
  return todas.lastWhere(
    (c) => c.nome == nome && c.tipo == TipoCategoria.despesa && c.paiId == paiId,
  );
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('G2 parser determinístico pt-BR', () {
    test('gasto por categoria: exemplos, variações e período', () {
      final p1 = _reconhecida(
        _interpretar('Quanto foi meu gasto com carro nos ultimos 6 meses?'),
      );
      expect(p1.intencao, IntencaoGastos.gastoCategoriaPeriodo);
      expect(p1.categoriaId, 2);
      expect(p1.semCategoria, isFalse);
      expect(p1.meses, 6);
      expect(p1.mes, isNull);

      final p2 = _reconhecida(
        _interpretar('Quanto gastei com Carro nos últimos 6 meses?'),
      );
      expect(p2.categoriaId, 2);
      expect(p2.meses, 6);

      final p3 = _reconhecida(_interpretar('gastos com carro em dezembro'));
      expect(p3.categoriaId, 2);
      expect(p3.meses, isNull);
      expect(p3.mes, DateTime(2026, 12, 1));

      final p4 = _reconhecida(
        _interpretar('quanto gastei com carro em 12/2026'),
      );
      expect(p4.mes, DateTime(2026, 12, 1));

      final p5 = _reconhecida(
        _interpretar('quanto gastei com carro em dez/2026'),
      );
      expect(p5.mes, DateTime(2026, 12, 1));

      final p6 = _reconhecida(
        _interpretar('quanto gastei com carro em 12/26'),
      );
      expect(p6.mes, DateTime(2026, 12, 1));

      final p7 = _reconhecida(
        _interpretar('quanto gastei com carro nos últimos 3'),
      );
      expect(p7.meses, 3);

      final p8 = _reconhecida(_interpretar('quanto gastei com carro'));
      expect(p8.meses, isNull);
      expect(p8.mes, DateTime(2027, 1, 1));

      final sub = _reconhecida(
        _interpretar('quanto gastei com Lazer em janeiro de 2027'),
      );
      expect(sub.categoriaId, 4);
      expect(sub.mes, DateTime(2027, 1, 1));

      final sem = _reconhecida(
        _interpretar('quanto gastei sem categoria em dezembro'),
      );
      expect(sem.semCategoria, isTrue);
      expect(sem.categoriaId, isNull);
      expect(sem.mes, DateTime(2026, 12, 1));

      final ano = _reconhecida(
        _interpretar('quanto gastei com carro em 2026?'),
      );
      expect(ano.categoriaId, 2);
      expect(ano.ano, 2026);
      expect(ano.mes, isNull);
      expect(ano.meses, isNull);

      final iso = _reconhecida(
        _interpretar('quanto gastei com carro em 2026-12'),
      );
      expect(iso.ano, isNull);
      expect(iso.mes, DateTime(2026, 12, 1));
    });

    test('categoria ambígua pede escolha com caminho e reexecuta com id', () {
      final r = _interpretar(
        'quanto gastei com manutenção nos últimos 3 meses',
      );
      expect(r, isA<InterpretacaoPrecisaEscolher>());
      final e = r as InterpretacaoPrecisaEscolher;
      expect(e.escolha.campo, CampoEscolha.categoria);
      expect(e.escolha.pendente.meses, 3);
      expect(
        e.opcoes.map((o) => o.rotulo),
        ['Carro › Manutenção', 'Casa › Manutenção'],
      );
      final pergunta = aplicarEscolhaGastos(e.escolha, e.opcoes[1]);
      expect(pergunta.intencao, IntencaoGastos.gastoCategoriaPeriodo);
      expect(pergunta.categoriaId, 6);
      expect(pergunta.meses, 3);
    });

    test('categoria desconhecida ou de receita pede opções', () {
      final desconhecida = _interpretar(
        'quanto gastei com xyz nos últimos 6 meses',
      );
      expect(desconhecida, isA<InterpretacaoPrecisaEscolher>());
      final e1 = desconhecida as InterpretacaoPrecisaEscolher;
      expect(e1.escolha.campo, CampoEscolha.categoria);
      expect(e1.escolha.pendente.meses, 6);
      expect(e1.opcoes, isEmpty);

      final receita = _interpretar(
        'quanto gastei com salário nos últimos 6 meses',
      );
      expect(receita, isA<InterpretacaoPrecisaEscolher>());
      final e2 = receita as InterpretacaoPrecisaEscolher;
      expect(e2.escolha.campo, CampoEscolha.categoria);
      expect(e2.escolha.mensagem, contains('categoria de receita'));
      expect(e2.opcoes, isEmpty);
    });

    test('maior parcela reconhece variações', () {
      for (final texto in [
        'Qual minha maior parcela hoje?',
        'qual a parcela mais alta?',
        'minha maior parcela do mês',
        'maior parcelamento',
      ]) {
        final p = _reconhecida(_interpretar(texto));
        expect(p.intencao, IntencaoGastos.maiorParcela, reason: texto);
      }
    });

    test('simular fatura: exemplo, valores e cartões', () {
      final p = _reconhecida(
        _interpretar(
          'Quantos meses preciso ficar sem gastar no cartão de crédito '
          'para que tenha uma fatura de 1000 reais?',
        ),
      );
      expect(p.intencao, IntencaoGastos.simularFatura);
      expect(p.valorAlvoCentavos, 100000);
      expect(p.cartaoId, isNull);

      final p2 = _reconhecida(
        _interpretar(
          'Quantos meses sem gastar no cartão para a fatura ficar em até R\$ 1.000?',
        ),
      );
      expect(p2.valorAlvoCentavos, 100000);
      expect(p2.cartaoId, isNull);

      final mil = _reconhecida(
        _interpretar(
          'Quantos meses sem gastar no cartão para a fatura ficar em até mil reais?',
        ),
      );
      expect(mil.valorAlvoCentavos, 100000);

      final centavos = _reconhecida(
        _interpretar(
          'Quantos meses sem gastar no cartão para a fatura ficar em até 1000,50?',
        ),
      );
      expect(centavos.valorAlvoCentavos, 100050);

      final nubank = _reconhecida(
        _interpretar(
          'Quantos meses sem gastar no cartão Nubank para a fatura ficar '
          'em até 1000?',
        ),
      );
      expect(nubank.cartaoId, 10);

      final desconhecido = _interpretar(
        'Quantos meses sem gastar no cartão xyz para a fatura ficar em até 1000?',
      );
      expect(desconhecido, isA<InterpretacaoPrecisaEscolher>());
      final e = desconhecido as InterpretacaoPrecisaEscolher;
      expect(e.escolha.campo, CampoEscolha.cartao);
      expect(e.escolha.pendente.valorAlvoCentavos, 100000);
      expect(
        e.opcoes.map((o) => o.rotulo),
        ['Nubank', 'Inter', 'Todos os cartões'],
      );
      expect(
        aplicarEscolhaGastos(e.escolha, e.opcoes[1]).cartaoId,
        11,
      );
      expect(
        aplicarEscolhaGastos(e.escolha, e.opcoes[2]).cartaoId,
        isNull,
      );

      final semValor = _interpretar(
        'Quantos meses sem gastar no cartão para a fatura?',
      );
      expect(semValor, isA<InterpretacaoNaoReconhecida>());
      expect(
        (semValor as InterpretacaoNaoReconhecida).mensagem,
        contains('valor'),
      );
    });

    test('comparar meses: regra de ano, ordem cronológica e negativos', () {
      final p = _reconhecida(_interpretar('Comparar novembro e dezembro'));
      expect(p.intencao, IntencaoGastos.compararMeses);
      expect(p.mesA, DateTime(2026, 11, 1));
      expect(p.mesB, DateTime(2026, 12, 1));

      final x = _reconhecida(
        _interpretar('dezembro x janeiro', hoje: DateTime(2027, 1, 15)),
      );
      expect(x.mesA, DateTime(2026, 12, 1));
      expect(x.mesB, DateTime(2027, 1, 1));

      final vs = _reconhecida(
        _interpretar('diferença entre 11/2026 e 12/2026'),
      );
      expect(vs.mesA, DateTime(2026, 11, 1));
      expect(vs.mesB, DateTime(2026, 12, 1));

      // Regra: mês sem ano é a ocorrência mais recente <= mês atual.
      final janFev = _reconhecida(
        _interpretar('comparar janeiro e fevereiro', hoje: DateTime(2027, 1, 15)),
      );
      expect(janFev.mesA, DateTime(2026, 2, 1));
      expect(janFev.mesB, DateTime(2027, 1, 1));

      final soUm = _interpretar('comparar apenas novembro');
      expect(soUm, isA<InterpretacaoNaoReconhecida>());
    });

    test('resumo do mês e frases fora do catálogo', () {
      final atual = _reconhecida(_interpretar('Como foi meu mês?'));
      expect(atual.intencao, IntencaoGastos.resumoMes);
      expect(atual.mes, DateTime(2027, 1, 1));

      final dez = _reconhecida(_interpretar('Como foi dezembro?'));
      expect(dez.mes, DateTime(2026, 12, 1));

      final resumo = _reconhecida(_interpretar('resumo de 12/2026'));
      expect(resumo.mes, DateTime(2026, 12, 1));

      for (final texto in [
        '',
        '   ',
        'qual a cor do céu?',
        'olá',
        'quanto gastei com carro nos últimos 30 meses',
      ]) {
        expect(
          _interpretar(texto),
          isA<InterpretacaoNaoReconhecida>(),
          reason: texto,
        );
      }
    });
  });

  group('AssistenteGastos: respostas determinísticas', () {
    test('gasto com categoria nos últimos meses e desambiguação', () async {
      await initializeDateFormatting('pt_BR');
      final (db, repo, servico) = await _abrirServico();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final todas = await repo.listarTodasCategorias();
      final carro = todas.firstWhere((c) => c.nome == 'Carro');
      final casa = todas.firstWhere((c) => c.nome == 'Casa');
      final manutencaoCarro = await _categoriaRepo(
        repo,
        'Manutenção',
        paiId: carro.id,
      );
      final manutencaoCasa = await _categoriaRepo(
        repo,
        'Manutenção',
        paiId: casa.id,
      );

      await _add(
        repo,
        descricao: 'Carro ago',
        valor: 10000,
        data: DateTime(2026, 8, 10),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Carro nov',
        valor: 20000,
        data: DateTime(2026, 11, 10),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Manutencao nov',
        valor: 5000,
        data: DateTime(2026, 11, 11),
        contaId: conta.id,
        categoriaId: manutencaoCarro.id,
      );
      await _add(
        repo,
        descricao: 'Carro jan',
        valor: 30000,
        data: DateTime(2027, 1, 10),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Carro fev fora',
        valor: 40000,
        data: DateTime(2027, 2, 10),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Manutencao casa',
        valor: 7000,
        data: DateTime(2026, 12, 5),
        contaId: conta.id,
        categoriaId: manutencaoCasa.id,
      );
      await _add(
        repo,
        descricao: 'Sem categoria',
        valor: 2000,
        data: DateTime(2026, 12, 6),
        contaId: conta.id,
      );

      final resp = await servico.responder(
        'Quanto foi meu gasto com carro nos ultimos 6 meses?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(resp.tipo, TipoRespostaGastos.resposta);
      expect(resp.titulo, 'Gastos com Carro');
      expect(resp.texto, contains(formatarMoeda(65000)));
      expect(resp.texto, contains('agosto de 2026'));
      expect(resp.texto, contains('janeiro de 2027'));
      expect(resp.texto, contains('Ago/2026: ${formatarMoeda(10000)}'));
      expect(resp.texto, contains('Nov/2026: ${formatarMoeda(25000)}'));
      expect(resp.texto, contains('Jan/2027: ${formatarMoeda(30000)}'));
      expect(resp.texto, isNot(contains('Fev/2027')));
      expect(resp.blocos, hasLength(2));
      final tabelaGasto = resp.blocos[1] as TabelaRespostaGastos;
      expect(tabelaGasto.colunas, ['Mês', 'Valor']);
      expect(tabelaGasto.linhas.first, [
        'Ago/2026',
        formatarMoeda(10000),
      ]);
      expect(tabelaGasto.linhas.last, [
        'Jan/2027',
        formatarMoeda(30000),
      ]);

      final anoInteiro = await servico.responder(
        'quanto gastei com carro em 2026?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(anoInteiro.titulo, 'Gastos com Carro');
      expect(
        anoInteiro.texto,
        contains(
          'Em 2026 você gastou ${formatarMoeda(35000)} com Carro.',
        ),
      );
      expect(anoInteiro.texto, isNot(contains('Jan/2027')));
      expect(anoInteiro.texto, isNot(contains('Fev/2027')));

      final ambiguo = await servico.responder(
        'quanto gastei com manutenção nos últimos 3 meses',
        hoje: DateTime(2027, 1, 15),
      );
      expect(ambiguo.tipo, TipoRespostaGastos.escolha);
      expect(ambiguo.opcoes.map((o) => o.rotulo), [
        'Carro › Manutenção',
        'Casa › Manutenção',
      ]);
      final escolhida = await servico.responderEscolha(
        ambiguo.escolha!,
        ambiguo.opcoes[0],
        hoje: DateTime(2027, 1, 15),
      );
      expect(escolhida.texto, contains(formatarMoeda(5000)));
      expect(escolhida.texto, contains('Manutenção'));

      final desconhecida = await servico.responder(
        'quanto gastei com xyz em dezembro',
        hoje: DateTime(2027, 1, 15),
      );
      expect(desconhecida.tipo, TipoRespostaGastos.escolha);
      expect(desconhecida.opcoes.first.rotulo, 'Casa'); // maior gasto em dez
      expect(
        desconhecida.opcoes.any((o) => o.rotulo == 'Sem categoria'),
        isTrue,
      );
      final escolhaCasa = await servico.responderEscolha(
        desconhecida.escolha!,
        desconhecida.opcoes.firstWhere((o) => o.rotulo == 'Casa'),
        hoje: DateTime(2027, 1, 15),
      );
      expect(escolhaCasa.texto, contains(formatarMoeda(7000)));
      expect(escolhaCasa.texto, contains('dezembro de 2026'));
    });

    test('maior parcela e simulação de fatura', () async {
      await initializeDateFormatting('pt_BR');
      final (db, repo, servico) = await _abrirServico();
      addTearDown(db.close);
      await repo.salvarCartao(Cartao(nome: 'Nubank'));
      final cartao = (await repo.listarCartoes()).single;
      await _add(
        repo,
        descricao: 'Notebook',
        valor: 900000,
        data: DateTime(2027, 1, 5),
        cartaoId: cartao.id,
        parcelas: 3,
      );

      final parcela = await servico.responder(
        'Qual minha maior parcela hoje?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(parcela.titulo, 'Maior parcela de janeiro de 2027');
      expect(parcela.texto, contains('Notebook (1/3)'));
      expect(parcela.texto, contains(formatarMoeda(300000)));
      expect(parcela.texto, contains('cartão Nubank'));
      expect(parcela.texto, contains('Restam 2 parcelas'));

      final sim = await servico.responder(
        'Quantos meses preciso ficar sem gastar no cartão de crédito '
        'para que tenha uma fatura de 1000 reais?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(sim.titulo, 'Simulação de fatura');
      expect(sim.texto, contains('Serão 3 meses'));
      expect(sim.texto, contains('abril de 2027'));
      expect(sim.texto, contains(formatarMoeda(0)));
      expect(sim.texto, contains('sem novas compras'));

      final simCard = await servico.responder(
        'Quantos meses sem gastar no cartão Nubank para a fatura ficar em até 1000?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(simCard.texto, contains('o cartão Nubank'));
      expect(simCard.texto, contains('Serão 3 meses'));
    });

    test('comparação entre meses, meses iguais e resumo', () async {
      await initializeDateFormatting('pt_BR');
      final (db, repo, servico) = await _abrirServico();
      addTearDown(db.close);
      final conta = (await repo.listarContas()).single;
      final todas = await repo.listarTodasCategorias();
      final casa = todas.firstWhere((c) => c.nome == 'Casa');
      final carro = todas.firstWhere((c) => c.nome == 'Carro');
      final salario = todas.firstWhere((c) => c.nome == 'Salário');

      await _add(
        repo,
        descricao: 'Salario nov',
        valor: 500000,
        data: DateTime(2026, 11, 5),
        tipo: TipoLancamento.receita,
        contaId: conta.id,
        categoriaId: salario.id,
      );
      await _add(
        repo,
        descricao: 'Casa nov',
        valor: 200000,
        data: DateTime(2026, 11, 6),
        contaId: conta.id,
        categoriaId: casa.id,
      );
      await _add(
        repo,
        descricao: 'Carro nov',
        valor: 10000,
        data: DateTime(2026, 11, 7),
        contaId: conta.id,
        categoriaId: carro.id,
      );
      await _add(
        repo,
        descricao: 'Salario dez',
        valor: 600000,
        data: DateTime(2026, 12, 5),
        tipo: TipoLancamento.receita,
        contaId: conta.id,
        categoriaId: salario.id,
      );
      await _add(
        repo,
        descricao: 'Casa dez',
        valor: 300000,
        data: DateTime(2026, 12, 6),
        contaId: conta.id,
        categoriaId: casa.id,
      );

      final comp = await servico.responder(
        'Comparar novembro e dezembro',
        hoje: DateTime(2027, 1, 15),
      );
      expect(comp.titulo, 'Comparação: Novembro de 2026 x Dezembro de 2026');
      expect(
        comp.texto,
        contains(
          'Receitas: ${formatarMoeda(500000)} → ${formatarMoeda(600000)}',
        ),
      );
      expect(
        comp.texto,
        contains(
          'Despesas: ${formatarMoeda(210000)} → ${formatarMoeda(300000)}',
        ),
      );
      expect(
        comp.texto,
        contains('Saldo: ${formatarMoeda(290000)} → ${formatarMoeda(300000)}'),
      );
      expect(
        comp.texto,
        contains(
          '• Casa: ${formatarMoeda(200000)} → ${formatarMoeda(300000)} '
          '(+${formatarMoeda(100000)}, +50%)',
        ),
      );
      expect(
        comp.texto,
        contains('• Carro: ${formatarMoeda(10000)} → ${formatarMoeda(0)}'),
      );
      expect(comp.texto, contains('sumiu'));
      expect(comp.blocos, hasLength(3));
      final tabelaResumo = comp.blocos[0] as TabelaRespostaGastos;
      expect(tabelaResumo.colunas, ['', 'Nov/2026', 'Dez/2026']);
      expect(tabelaResumo.linhas.first, [
        'Receitas',
        formatarMoeda(500000),
        formatarMoeda(600000),
      ]);
      final tabelaDif = comp.blocos[2] as TabelaRespostaGastos;
      expect(tabelaDif.colunas, ['Categoria', 'Antes', 'Depois', 'Δ']);
      expect(tabelaDif.linhas.first.first, 'Casa');
      expect(tabelaDif.linhas.first[3], contains('+50%'));
      expect(tabelaDif.linhas[1].first, 'Carro');
      expect(tabelaDif.linhas[1][3], contains('sumiu'));

      final iguais = await servico.responder(
        'comparar novembro e novembro',
        hoje: DateTime(2027, 1, 15),
      );
      expect(iguais.texto, contains('Os dois meses são iguais'));

      final resumo = await servico.responder(
        'Como foi meu mês?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(resumo.titulo, 'Resumo de janeiro de 2027');
      expect(resumo.texto, contains('Ainda não há receitas nem despesas'));

      final resumoDez = await servico.responder(
        'Como foi dezembro?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(resumoDez.titulo, 'Resumo de dezembro de 2026');
      expect(resumoDez.texto, contains(formatarMoeda(600000)));
      expect(resumoDez.texto, contains('Casa'));
    });

    test('ajuda para pergunta não reconhecida e vazia', () async {
      final (db, _, servico) = await _abrirServico();
      addTearDown(db.close);
      final ajuda = await servico.responder(
        'qual a cor do céu?',
        hoje: DateTime(2027, 1, 15),
      );
      expect(ajuda.tipo, TipoRespostaGastos.ajuda);
      expect(ajuda.texto, contains('Quanto gastei com Carro'));
      expect(ajuda.texto, contains('Qual minha maior parcela'));
      expect(ajuda.texto, contains('Comparar novembro e dezembro'));

      final vazia = await servico.responder(
        '   ',
        hoje: DateTime(2027, 1, 15),
      );
      expect(vazia.tipo, TipoRespostaGastos.ajuda);
    });
  });
}
