import 'package:contas_simples/data/assistente_gastos.dart';
import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/ui/util.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _cap6Gb = CapacidadeDispositivo(
  totalRamBytes: 6000000000,
  availRamBytes: 3000000000,
  freeStorageBytes: 5000000000,
  isLowRamDevice: false,
  is64Bit: true,
  android: true,
);

const _cap4Gb = CapacidadeDispositivo(
  totalRamBytes: 4000000000,
  availRamBytes: 2000000000,
  freeStorageBytes: 8000000000,
  isLowRamDevice: false,
  is64Bit: true,
  android: true,
);

class _DetectorFalso extends DetectorCapacidade {
  _DetectorFalso(this.resultado);
  final CapacidadeDispositivo resultado;

  @override
  Future<CapacidadeDispositivo> detectar() async => resultado;
}

class _MotorIaFalso implements MotorIaLocal {
  _MotorIaFalso({this.resposta, List<String?>? respostas})
    : _fila = [...?respostas];

  String? resposta;
  final List<String?> _fila;
  @override
  final ValueNotifier<EstadoModeloLocal> estado = ValueNotifier(
    EstadoModeloLocal.pronto,
  );
  @override
  final ValueNotifier<double> progressoDownload = ValueNotifier(0);
  @override
  String? ultimoErro;
  @override
  bool removeuLegado = false;

  int chamadasGerar = 0;
  String? ultimoSistema;
  String? ultimoPrompt;
  int? ultimoMaxTokens;
  final List<
    ({String sistema, String prompt, int maxTokens, double? temperatura})
  >
  chamadas = [];

  @override
  void configurarModelo(InfoModeloLocal modelo) {}

  @override
  Future<void> inicializar() async {}

  @override
  Future<void> baixarModelo() async {}

  @override
  void cancelarDownload() {}

  @override
  Future<void> removerModelo() async {
    estado.value = EstadoModeloLocal.naoBaixado;
  }

  @override
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
    double? temperatura,
  }) async {
    chamadasGerar++;
    ultimoSistema = sistema;
    ultimoPrompt = prompt;
    ultimoMaxTokens = maxTokens;
    chamadas.add((
      sistema: sistema,
      prompt: prompt,
      maxTokens: maxTokens,
      temperatura: temperatura,
    ));
    if (_fila.isNotEmpty) return _fila.removeAt(0);
    return resposta;
  }

  @override
  Future<void> liberarMemoria() async {}
}

Future<({
  Database db,
  Repositorio repo,
  _MotorIaFalso motor,
  AssistenteGastos servico,
})>
_preparar({
  String? respostaIa,
  List<String?>? respostasIa,
  bool ligarIa = true,
  CapacidadeDispositivo capacidade = _cap6Gb,
}) async {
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
  final motor = _MotorIaFalso(resposta: respostaIa, respostas: respostasIa);
  final assistente = AssistenteLocal(
    repo,
    detector: _DetectorFalso(capacidade),
    motor: motor,
  );
  await assistente.carregar();
  if (ligarIa) await assistente.definirModeloLocalAtivo(true);
  final servico = AssistenteGastos(repo, assistente);
  return (db: db, repo: repo, motor: motor, servico: servico);
}

Future<void> _add(
  Repositorio repo, {
  required String descricao,
  required int valor,
  required DateTime data,
  int? cartaoId,
  int? categoriaId,
  int? parcelas,
}) async {
  final conta = (await repo.listarContas()).single;
  await repo.salvarLancamento(
    Lancamento(
      descricao: descricao,
      valor: valor,
      data: data,
      contaId: cartaoId == null ? conta.id : null,
      cartaoId: cartaoId,
      categoriaId: categoriaId,
      parcelas: parcelas,
    ),
  );
}

Future<void> _semearDados(Repositorio repo) async {
  await repo.salvarCartao(Cartao(nome: 'Nubank'));
  final cartao = (await repo.listarCartoes()).single;
  final carro = (await repo.listarTodasCategorias()).firstWhere(
    (c) => c.nome == 'Carro',
  );
  await _add(
    repo,
    descricao: 'Uber nov',
    valor: 15000,
    data: DateTime(2026, 11, 10),
    categoriaId: carro.id,
  );
  await _add(
    repo,
    descricao: 'Uber jan',
    valor: 5000,
    data: DateTime(2027, 1, 10),
    categoriaId: carro.id,
  );
  await _add(
    repo,
    descricao: 'Notebook',
    valor: 900000,
    data: DateTime(2027, 1, 5),
    cartaoId: cartao.id,
    parcelas: 3,
  );
}

const _fraseForaDoParser = 'me explica isso pra mim';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  test(
    'deterministico nao chama motor; fora do parser a IA gera SQL, consulta e resume',
    () async {
      final amb = await _preparar(
        respostasIa: [
          '```sql\n'
              'SELECT l.descricao AS descricao, l.valor AS valor '
              'FROM lancamentos l '
              "WHERE l.tipo = 1 AND l.descricao LIKE '%Uber%' "
              'ORDER BY l.data;\n'
              '```\n'
              'Essa consulta lista os gastos com Uber.',
          'Você gastou R\$ 150,00 com Uber em novembro e R\$ 50,00 em janeiro.',
        ],
      );
      addTearDown(amb.db.close);
      await _semearDados(amb.repo);
      final hoje = DateTime(2027, 1, 15);

      // Determinístico: não chama o motor.
      final conhecida = await amb.servico.responder(
        'Quanto gastei com Carro nos últimos 6 meses?',
        hoje: hoje,
      );
      expect(conhecida.usouIaLocal, isFalse);
      expect(conhecida.texto, contains(formatarMoeda(20000)));
      expect(amb.motor.chamadasGerar, 0);

      // Fora do parser: IA gera SQL somente leitura, app executa e resume.
      final viaIa = await amb.servico.responder(
        _fraseForaDoParser,
        hoje: hoje,
      );
      expect(viaIa.usouIaLocal, isTrue);
      expect(viaIa.titulo, 'Resposta');
      expect(viaIa.texto, contains('R\$ 150,00'));
      final tabelas = viaIa.blocos.whereType<TabelaRespostaGastos>().toList();
      expect(tabelas, hasLength(1));
      expect(tabelas.single.colunas, ['Descricao', 'Valor']);
      expect(tabelas.single.linhas.first[1], formatarMoeda(15000));
      expect(tabelas.single.direita, contains(1));

      expect(amb.motor.chamadasGerar, 2);
      final chamadaSql = amb.motor.chamadas[0];
      expect(chamadaSql.maxTokens, 340);
      expect(chamadaSql.temperatura, 0.1);
      expect(chamadaSql.sistema, contains('SQLite'));
      expect(chamadaSql.sistema, contains('lancamentos'));
      expect(chamadaSql.sistema, contains('COALESCE(l.fatura, l.data)'));
      expect(
        chamadaSql.sistema,
        contains('substr(COALESCE(l.fatura, l.data), 1, 4)'),
      );
      expect(chamadaSql.sistema, contains('Hoje é 2027-01-15'));
      expect(chamadaSql.prompt, contains(_fraseForaDoParser));

      final chamadaResumo = amb.motor.chamadas[1];
      expect(chamadaResumo.maxTokens, 160);
      expect(chamadaResumo.temperatura, 0.2);
      expect(chamadaResumo.prompt, contains('Pergunta: "$_fraseForaDoParser"'));
      expect(chamadaResumo.prompt, contains('Uber nov'));
      expect(chamadaResumo.prompt, contains('15000'));
      expect(chamadaResumo.prompt, contains(formatarMoeda(15000)));
    },
  );

  test('ano inteiro com categoria reconhecida usa o deterministico', () async {
    final amb = await _preparar(respostasIa: ['SELECT 1 AS x', 'resposta']);
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);

    final r = await amb.servico.responder(
      'Quanto gastei com Carro em 2026?',
      hoje: DateTime(2027, 1, 15),
    );
    expect(r.usouIaLocal, isFalse);
    expect(r.titulo, 'Gastos com Carro');
    expect(r.texto, contains('Em 2026 você gastou'));
    expect(r.texto, contains(formatarMoeda(15000)));
    expect(amb.motor.chamadasGerar, 0);
  });

  test(
    'categoria desconhecida ou qualificador extra vai para o SQL quando a IA esta pronta',
    () async {
      final amb = await _preparar(
        respostasIa: [
          'SELECT SUM(l.valor) AS total_centavos FROM lancamentos l '
              "WHERE l.tipo = 1 AND l.descricao LIKE '%Uber%'",
          'Você gastou R\$ 200,00 com Uber.',
          'SELECT SUM(l.valor) AS total_centavos FROM lancamentos l '
              'WHERE l.tipo = 1 AND l.cartao_id IS NOT NULL',
          'Esses são os gastos no cartão que você pediu.',
        ],
      );
      addTearDown(amb.db.close);
      await _semearDados(amb.repo);
      final hoje = DateTime(2027, 1, 15);

      // Cue de gasto + "uber" (não é categoria) antes pedia categoria;
      // com IA pronta, consulta direto.
      final r1 = await amb.servico.responder(
        'quanto gastei com uber em janeiro de 2027?',
        hoje: hoje,
      );
      expect(r1.usouIaLocal, isTrue);
      expect(r1.texto, contains('Uber'));
      expect(r1.texto, contains('200,00'));
      expect(amb.motor.chamadasGerar, 2);

      // Categoria reconhecida, mas com filtro que o parser não entende
      // (cartão e ano) também vai para o SQL.
      final r2 = await amb.servico.responder(
        'quanto gastei com carro no cartão nubank em janeiro de 2027?',
        hoje: hoje,
      );
      expect(r2.usouIaLocal, isTrue);
      expect(r2.texto, contains('cartão'));
      expect(amb.motor.chamadasGerar, 4);
    },
  );

  test('consulta SQL invalida tenta corrigir uma vez', () async {
    final amb = await _preparar(
      respostasIa: [
        'SELECT coluna_errada FROM lancamentos',
        'SELECT COUNT(*) AS quantidade FROM lancamentos',
        'Há lançamentos registrados na sua base.',
      ],
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);

    final r = await amb.servico.responder(
      _fraseForaDoParser,
      hoje: DateTime(2027, 1, 15),
    );
    expect(r.usouIaLocal, isTrue);
    expect(r.texto, contains('lançamentos registrados'));
    expect(amb.motor.chamadasGerar, 3);
    expect(amb.motor.chamadas[1].prompt, contains('Sua consulta anterior falhou'));
    expect(amb.motor.chamadas[1].prompt, contains('coluna_errada'));
  });

  test('pergunta de financiamento responde com dados das parcelas', () async {
    final amb = await _preparar(
      respostasIa: [
        'SELECT l.descricao AS descricao, '
            'MAX(COALESCE(l.fatura, l.data)) AS ultima_parcela, '
            'MAX(l.parcelas) AS total_parcelas '
            'FROM lancamentos l WHERE l.tipo = 1 AND l.parcelas > 1 '
            "AND l.descricao LIKE '%hb20%' GROUP BY l.descricao",
        'O financiamento do HB20x termina em 2029-03-30.',
      ],
    );
    addTearDown(amb.db.close);
    final conta = (await amb.repo.listarContas()).single;
    await amb.repo.salvarLancamento(
      Lancamento(
        descricao: 'HB20x',
        valor: 170000,
        data: DateTime(2026, 4, 30),
        contaId: conta.id,
        parcelas: 36,
      ),
    );
    final hoje = DateTime(2027, 1, 15);

    final r = await amb.servico.responder(
      'em que ano acabo o financiamento do HB20?',
      hoje: hoje,
    );
    expect(r.usouIaLocal, isTrue);
    expect(r.titulo, 'Resposta');
    expect(r.texto, contains('30/03/2029'));
    final tabela = r.blocos.whereType<TabelaRespostaGastos>().single;
    expect(tabela.linhas.first, contains('30/03/2029'));
    expect(tabela.linhas.first, contains('36'));
  });

  test('resumo com numero inventado cai na tabela deterministica', () async {
    final amb = await _preparar(
      respostasIa: [
        'SELECT SUM(l.valor) AS total_centavos FROM lancamentos l WHERE l.tipo = 1',
        'Você gastou R\$ 999,00 no total.',
      ],
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final hoje = DateTime(2027, 1, 15);

    final r = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(r.usouIaLocal, isTrue);
    expect(r.texto, 'Encontrei estes dados para a sua pergunta.');
    expect(
      r.blocos.whereType<TextoRespostaGastos>().first.texto,
      contains('Encontrei estes dados'),
    );
    final tabela = r.blocos.whereType<TabelaRespostaGastos>().single;
    expect(tabela.colunas, ['Total']);
    expect(tabela.linhas.single.single, startsWith('R\$'));
    expect(amb.motor.chamadasGerar, 2);
  });

  test('consulta sem linhas responde sem chamar o resumo', () async {
    final amb = await _preparar(
      respostasIa: ['SELECT descricao FROM lancamentos WHERE 1 = 0'],
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);

    final r = await amb.servico.responder(
      _fraseForaDoParser,
      hoje: DateTime(2027, 1, 15),
    );
    expect(r.usouIaLocal, isTrue);
    expect(r.titulo, 'Resposta');
    expect(r.texto, 'Não encontrei dados para responder a essa pergunta.');
    expect(amb.motor.chamadasGerar, 1);
  });

  test('SQL ausente, invalido ou proibido cai na ajuda e nao altera o banco', () async {
    final amb = await _preparar();
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final antes =
        (await amb.db.rawQuery(
              'SELECT COUNT(*) AS n FROM lancamentos',
            )).first['n']
            as int;
    final respostas = <String?>[
      null,
      'não sei responder',
      'NAO_SE_APLICA',
      'DELETE FROM lancamentos',
      'SELECT * FROM usuario',
      'SELECT * FROM preferencias',
      'SELECT * FROM sqlite_master',
      'SELECT * FROM lancamentos WHERE coluna_inexistente = 1',
    ];
    for (final resposta in respostas) {
      amb.motor.resposta = resposta;
      final r = await amb.servico.responder(
        _fraseForaDoParser,
        hoje: DateTime(2027, 1, 15),
      );
      expect(
        r.tipo,
        TipoRespostaGastos.ajuda,
        reason: 'resposta: $resposta',
      );
      expect(r.usouIaLocal, isFalse, reason: 'resposta: $resposta');
    }
    final depois =
        (await amb.db.rawQuery(
              'SELECT COUNT(*) AS n FROM lancamentos',
            )).first['n']
            as int;
    expect(depois, antes);
  });

  test('sem IA ligada ou em aparelho de 4 GB nunca chama o motor', () async {
    final desligada = await _preparar(
      respostasIa: ['SELECT 1 AS x', 'resposta'],
      ligarIa: false,
    );
    addTearDown(desligada.db.close);
    await _semearDados(desligada.repo);
    final r1 = await desligada.servico.responder(
      _fraseForaDoParser,
      hoje: DateTime(2027, 1, 15),
    );
    expect(r1.tipo, TipoRespostaGastos.ajuda);
    expect(desligada.motor.chamadasGerar, 0);

    final cap4 = await _preparar(
      respostasIa: ['SELECT 1 AS x', 'resposta'],
      capacidade: _cap4Gb,
    );
    addTearDown(cap4.db.close);
    await _semearDados(cap4.repo);
    final r2 = await cap4.servico.responder(
      _fraseForaDoParser,
      hoje: DateTime(2027, 1, 15),
    );
    expect(r2.tipo, TipoRespostaGastos.ajuda);
    expect(cap4.motor.chamadasGerar, 0);
  });
}
