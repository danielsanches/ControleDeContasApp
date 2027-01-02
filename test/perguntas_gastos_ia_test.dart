import 'package:contas_simples/data/assistente_gastos.dart';
import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:contas_simples/data/perguntas_gastos.dart';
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
  _MotorIaFalso({this.resposta});

  String? resposta;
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
  }) async {
    chamadasGerar++;
    ultimoSistema = sistema;
    ultimoPrompt = prompt;
    ultimoMaxTokens = maxTokens;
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
  final motor = _MotorIaFalso(resposta: respostaIa);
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

  test('IA so e chamada quando o deterministico nao reconhece', () async {
    final amb = await _preparar(
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6}',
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

    // Fora do parser: usa a IA só para extrair a intenção.
    final viaIa = await amb.servico.responder(
      _fraseForaDoParser,
      hoje: hoje,
    );
    expect(viaIa.usouIaLocal, isTrue);
    expect(viaIa.titulo, 'Gastos com Carro');
    expect(viaIa.texto, contains(formatarMoeda(20000)));
    expect(amb.motor.chamadasGerar, 1);
    expect(amb.motor.ultimoMaxTokens, 200);
    expect(amb.motor.ultimoSistema, contains('gasto_categoria_periodo'));
    expect(amb.motor.ultimoSistema, contains('valorAlvo'));
    expect(amb.motor.ultimoPrompt, contains('Data de hoje: 2027-01-15'));
    expect(amb.motor.ultimoPrompt, contains('mês atual: 2027-01'));
    expect(amb.motor.ultimoPrompt, contains('Carro (despesa)'));
    expect(amb.motor.ultimoPrompt, contains('Cartões: Nubank'));
  });

  test('IA com categoria desconhecida pede escolha e usa numeros do banco', () async {
    final amb = await _preparar(
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Categoria Fantasma","meses":6}',
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final hoje = DateTime(2027, 1, 15);

    final r = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(r.tipo, TipoRespostaGastos.escolha);
    expect(r.usouIaLocal, isTrue);
    expect(r.escolha!.campo, CampoEscolha.categoria);
    expect(r.opcoes.any((o) => o.rotulo == 'Carro'), isTrue);

    final escolhida = await amb.servico.responderEscolha(
      r.escolha!,
      r.opcoes.firstWhere((o) => o.rotulo == 'Carro'),
      hoje: hoje,
    );
    expect(escolhida.texto, contains(formatarMoeda(20000)));
    expect(amb.motor.chamadasGerar, 1);
  });

  test('IA com cartao desconhecido mostra opcoes sem inventar', () async {
    final amb = await _preparar(
      respostaIa:
          '{"intencao":"simular_fatura","valorAlvo":100000,"cartao":"Cartao Fantasma"}',
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);

    final r = await amb.servico.responder(
      _fraseForaDoParser,
      hoje: DateTime(2027, 1, 15),
    );
    expect(r.tipo, TipoRespostaGastos.escolha);
    expect(r.usouIaLocal, isTrue);
    expect(r.escolha!.campo, CampoEscolha.cartao);
    expect(
      r.opcoes.map((o) => o.rotulo),
      ['Nubank', 'Todos os cartões'],
    );
  });

  test('sem IA ligada ou em aparelho de 4 GB nunca chama o motor', () async {
    final desligada = await _preparar(
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6}',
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
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6}',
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

  test('JSON invalido, desconhecido ou fora dos limites cai na ajuda', () async {
    final amb = await _preparar();
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final hoje = DateTime(2027, 1, 15);
    final invalidos = <String?>[
      null,
      'não sei responder',
      '{"intencao":"inventada"}',
      '{"intencao":"nao_reconhecida"}',
      '{"intencao":42}',
      '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":99}',
      '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":0}',
      '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":"6"}',
      '{"intencao":"gasto_categoria_periodo","categoria":"Carro","mes":"2026-13"}',
      '{"intencao":"gasto_categoria_periodo","categoria":123,"meses":6}',
      '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6,"mes":"2026-12"}',
      '{"intencao":"simular_fatura","valorAlvo":0}',
      '{"intencao":"simular_fatura","valorAlvo":"100000"}',
      '{"intencao":"simular_fatura","valorAlvo":100000,"cartao":123}',
      '{"intencao":"comparar_meses","mesA":"2026-12"}',
      '{"intencao":"comparar_meses","mesA":"2026-12","mesB":"dez/2026"}',
      '{"intencao":"resumo_mes","mes":"dezembro"}',
    ];
    for (final resposta in invalidos) {
      amb.motor.resposta = resposta;
      final r = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
      expect(
        r.tipo,
        TipoRespostaGastos.ajuda,
        reason: 'resposta: $resposta',
      );
      expect(r.usouIaLocal, isFalse, reason: 'resposta: $resposta');
    }
    expect(amb.motor.chamadasGerar, invalidos.length);
  });

  test('JSON valido funciona para as demais intencoes', () async {
    final amb = await _preparar();
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final hoje = DateTime(2027, 1, 15);

    amb.motor.resposta = '{"intencao":"maior_parcela"}';
    final parcela = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(parcela.usouIaLocal, isTrue);
    expect(parcela.titulo, 'Maior parcela de janeiro de 2027');
    expect(parcela.texto, contains('Notebook (1/3)'));

    amb.motor.resposta =
        '{"intencao":"simular_fatura","valorAlvo":100000,"cartao":"Todos os cartões"}';
    final sim = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(sim.usouIaLocal, isTrue);
    expect(sim.titulo, 'Simulação de fatura');

    amb.motor.resposta =
        '{"intencao":"comparar_meses","mesA":"2026-12","mesB":"2026-11"}';
    final comp = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(comp.usouIaLocal, isTrue);
    expect(comp.titulo, 'Comparação: Novembro de 2026 x Dezembro de 2026');

    amb.motor.resposta = '{"intencao":"resumo_mes","mes":"2026-12"}';
    final resumo = await amb.servico.responder(_fraseForaDoParser, hoje: hoje);
    expect(resumo.usouIaLocal, isTrue);
    expect(resumo.titulo, 'Resumo de dezembro de 2026');
  });

  test('prompt lista ate 30 categorias por uso com caminho e tipo', () async {
    final amb = await _preparar(
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Carro","meses":6}',
    );
    addTearDown(amb.db.close);
    final repo = amb.repo;
    final carro = (await repo.listarTodasCategorias()).firstWhere(
      (c) => c.nome == 'Carro',
    );
    for (var i = 1; i <= 35; i++) {
      final nome = 'Categoria ${i.toString().padLeft(2, '0')}';
      await repo.salvarCategoria(
        Categoria(nome: nome, tipo: TipoCategoria.despesa),
      );
    }
    final todas = await repo.listarTodasCategorias();
    final usada = todas.firstWhere((c) => c.nome == 'Categoria 35');
    final salario = todas.firstWhere((c) => c.nome == 'Salário');
    await repo.salvarCategoria(
      Categoria(
        nome: 'Manutenção',
        tipo: TipoCategoria.despesa,
        paiId: carro.id,
      ),
    );
    final manutencao = (await repo.listarTodasCategorias()).firstWhere(
      (c) => c.nome == 'Manutenção',
    );
    await _add(
      repo,
      descricao: 'Compra usada',
      valor: 30000,
      data: DateTime(2027, 1, 10),
      categoriaId: usada.id,
    );
    await _add(
      repo,
      descricao: 'Revisao',
      valor: 20000,
      data: DateTime(2027, 1, 11),
      categoriaId: manutencao.id,
    );
    final conta = (await repo.listarContas()).single;
    await repo.salvarLancamento(
      Lancamento(
        descricao: 'Salario',
        valor: 1000,
        data: DateTime(2027, 1, 5),
        tipo: TipoLancamento.receita,
        contaId: conta.id,
        categoriaId: salario.id,
      ),
    );

    await amb.servico.responder(_fraseForaDoParser, hoje: DateTime(2027, 1, 15));
    final prompt = amb.motor.ultimoPrompt!;
    final inicio = prompt.indexOf('Categorias (nome | tipo): ') +
        'Categorias (nome | tipo): '.length;
    final fim = prompt.indexOf('\nCartões:');
    final linhas = prompt.substring(inicio, fim).split('; ');
    expect(linhas, hasLength(30));
    expect(linhas.first, 'Categoria 35 (despesa)');
    expect(linhas[1], 'Carro (despesa)');
    expect(linhas[2], 'Carro › Manutenção (despesa)');
    expect(prompt, contains('Salário (receita)'));
    expect(prompt, isNot(contains('Categoria 23 (despesa)')));
  });

  test('subcategoria devolvida pela IA volta para a principal citada', () async {
    final amb = await _preparar(
      respostaIa:
          '{"intencao":"gasto_categoria_periodo","categoria":"Carro › Manutenção","meses":6}',
    );
    addTearDown(amb.db.close);
    await _semearDados(amb.repo);
    final repo = amb.repo;
    final carro = (await repo.listarTodasCategorias()).firstWhere(
      (c) => c.nome == 'Carro',
    );
    await repo.salvarCategoria(
      Categoria(
        nome: 'Manutenção',
        tipo: TipoCategoria.despesa,
        paiId: carro.id,
      ),
    );
    final manutencao = (await repo.listarTodasCategorias()).firstWhere(
      (c) => c.nome == 'Manutenção' && c.paiId == carro.id,
    );
    await _add(
      repo,
      descricao: 'Revisao',
      valor: 7000,
      data: DateTime(2027, 1, 10),
      categoriaId: manutencao.id,
    );

    final pergunta = 'quanto eu desembolsei com carro nos ultimos seis meses';
    final r = await amb.servico.responder(pergunta, hoje: DateTime(2027, 1, 15));
    expect(r.usouIaLocal, isTrue);
    expect(r.titulo, 'Gastos com Carro');
    expect(r.texto, contains(formatarMoeda(27000)));

    // Se a pergunta cita a subcategoria, mantém a subcategoria devolvida.
    final rFilha = await amb.servico.responder(
      'quanto eu desembolsei com manutenção nos ultimos seis meses',
      hoje: DateTime(2027, 1, 15),
    );
    expect(rFilha.titulo, 'Gastos com Manutenção');
    expect(rFilha.texto, contains(formatarMoeda(7000)));
  });
}
