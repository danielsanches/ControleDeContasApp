import 'package:contas_simples/data/assistente_local.dart';
import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/leitor_comprovante.dart';
import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _LeitorFalso implements LeitorComprovante {
  @override
  bool get suportado => true;

  @override
  Future<String?> lerTexto(OrigemImagemComprovante origem) async => null;

  @override
  Future<String?> recuperarTextoPendente() async => null;
}

class _DetectorFalso extends DetectorCapacidade {
  _DetectorFalso(this.resultado);
  final CapacidadeDispositivo resultado;

  @override
  Future<CapacidadeDispositivo> detectar() async => resultado;
}

class _MotorIaFalso implements MotorIaLocal {
  _MotorIaFalso({
    EstadoModeloLocal inicial = EstadoModeloLocal.pronto,
    this.resposta,
  }) : estado = ValueNotifier(inicial);

  @override
  final ValueNotifier<EstadoModeloLocal> estado;
  @override
  final ValueNotifier<double> progressoDownload = ValueNotifier(0);
  @override
  String? ultimoErro;
  final String? resposta;
  int chamadasGerar = 0;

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
    return resposta;
  }

  @override
  Future<void> liberarMemoria() async {}
}

Future<(Database, Repositorio)> _abrirBancoEmMemoria() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 5,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Teste');
      },
    ),
  );
  return (db, Repositorio(db));
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('CapacidadeDispositivo e trava de memoria (< 4 GB)', () {
    test('desabilita modelo local automaticamente em aparelho com menos de 4 GB', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 3000000000, // ~2,8 GB (aparelho de 3 GB)
            availRamBytes: 1200000000,
            freeStorageBytes: 8000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
      );
      await assistente.carregar();

      expect(assistente.capacidade.suportaModeloLocal, isFalse);
      expect(assistente.modeloLocalAtivo.value, isFalse);

      // Mesmo tentando ligar, permanece desabilitado
      await assistente.definirModeloLocalAtivo(true);
      expect(assistente.modeloLocalAtivo.value, isFalse);
    });

    test('permite habilitar modelo local em Android 64-bit com 6 GB e espaco livre', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 6000000000,
            availRamBytes: 2500000000,
            freeStorageBytes: 5000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
      );
      await assistente.carregar();

      expect(assistente.capacidade.suportaModeloLocal, isTrue);
      expect(assistente.capacidade.memoriaConfortavel, isTrue);
      expect(assistente.modeloLocalAtivo.value, isFalse);

      await assistente.definirModeloLocalAtivo(true);
      expect(assistente.modeloLocalAtivo.value, isTrue);
    });
  });

  group('Parser rapido pt-BR', () {
    late Database db;
    late Repositorio repo;
    late AssistenteLocal assistente;

    setUp(() async {
      final aberto = await _abrirBancoEmMemoria();
      db = aberto.$1;
      repo = aberto.$2;
      assistente = AssistenteLocal(repo);
    });

    tearDown(() => db.close());

    test('extrai valor, data relativa, cartao, parcelas e categoria', () {
      final rascunho = assistente.interpretarTextoRapido(
        'mercado 85,50 no Nubank ontem 2x',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 10,
            nome: 'Alimentação',
            tipo: TipoCategoria.despesa,
            icone: 'bi-cart3',
            cor: '#74bc8c',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Carteira')],
        cartoes: [Cartao(id: 2, nome: 'Nubank')],
      );

      expect(rascunho.tipo, TipoLancamento.despesa);
      expect(rascunho.valorCentavos, 8550);
      expect(rascunho.data, DateTime(2026, 12, 6));
      expect(rascunho.origemChave, 'cartao:2');
      expect(rascunho.categoriaId, 10);
      expect(rascunho.parcelas, 2);
      expect(rascunho.descricao, 'Mercado');
    });

    test('identifica receita e despesa fixa corretamente', () {
      final receita = assistente.interpretarTextoRapido(
        'recebi salário 5.200,00 hoje',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 20,
            nome: 'Salário',
            tipo: TipoCategoria.receita,
            icone: 'bi-cash',
            cor: '#58a876',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Conta Corrente')],
        cartoes: const [],
      );
      expect(receita.tipo, TipoLancamento.receita);
      expect(receita.valorCentavos, 520000);
      expect(receita.categoriaId, 20);

      final fixa = assistente.interpretarTextoRapido(
        'internet 119,90 fixa',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: const [],
        contas: const [],
        cartoes: const [],
      );
      expect(fixa.valorCentavos, 11990);
      expect(fixa.fixa, isTrue);
      expect(fixa.descricao, 'Internet');
    });
  });

  group('Historico, duplicidade e pulso mensal', () {
    test('sugere categoria/origem e detecta possivel duplicidade', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final contas = await repo.listarContas();
      final cats = await repo.listarTodasCategoriasAtivas();
      final catDespesa = cats.firstWhere((c) => c.tipo == TipoCategoria.despesa);

      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Uber aeroporto',
          valor: 4500,
          data: DateTime(2026, 12, 7),
          tipo: TipoLancamento.despesa,
          contaId: contas.first.id,
          categoriaId: catDespesa.id,
        ),
      );

      final assistente = AssistenteLocal(repo);
      final sug = await assistente.sugerirPorDescricao(
        'uber',
        tipo: TipoLancamento.despesa,
        categorias: cats,
        contas: contas,
        cartoes: const [],
      );

      expect(sug, isNotNull);
      expect(sug!.categoriaId, catDespesa.id);
      expect(sug.origemChave, 'conta:${contas.first.id}');

      final dup = await assistente.buscarPossivelDuplicidade(
        tipo: TipoLancamento.despesa,
        descricao: 'uber aeroporto',
        valorCentavos: 4500,
        data: DateTime(2026, 12, 7),
      );
      expect(dup, isNotNull);

      final naoDup = await assistente.buscarPossivelDuplicidade(
        tipo: TipoLancamento.despesa,
        descricao: 'uber aeroporto',
        valorCentavos: 5200,
        data: DateTime(2026, 12, 7),
      );
      expect(naoDup, isNull);
    });

    test('gera dica de atencao quando categoria passa da media dos meses anteriores', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final contas = await repo.listarContas();
      final cats = await repo.listarTodasCategoriasAtivas();
      final catDespesa = cats.firstWhere((c) => c.tipo == TipoCategoria.despesa);

      // Historico: R$ 200 em out e nov
      for (final mes in [10, 11]) {
        await repo.salvarLancamento(
          Lancamento(
            descricao: 'Gasto mensal',
            valor: 20000,
            data: DateTime(2026, mes, 5),
            tipo: TipoLancamento.despesa,
            contaId: contas.first.id,
            categoriaId: catDespesa.id,
          ),
        );
      }
      // Dezembro: R$ 350 (+75% acima da media)
      await repo.salvarLancamento(
        Lancamento(
          descricao: 'Gasto extra',
          valor: 35000,
          data: DateTime(2026, 12, 5),
          tipo: TipoLancamento.despesa,
          contaId: contas.first.id,
          categoriaId: catDespesa.id,
        ),
      );

      final assistente = AssistenteLocal(repo);
      final dica = await assistente.gerarPulsoMensal(DateTime(2026, 12, 7));

      expect(dica, isNotNull);
      expect(dica!.tom, TomDica.atencao);
      expect(dica.titulo, contains(catDespesa.nome));
    });
  });

  group('Fase 2: Motor IA local (explicarMes e refinamento JSON)', () {
    test('explicarMes usa IA local quando pronta e cai para resumo local se indisponivel', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final graficoVazio = RelGrafico(const [], const []);
      final evolucaoVazia = RelEvolucao(
        graficoVazio,
        graficoVazio,
        graficoVazio,
      );
      final rel = Relatorio(
        totalReceitas: 500000,
        totalDespesas: 200000,
        despesas: [
          RelCategoria(
            id: 1,
            nome: 'Moradia',
            icone: 'bi-house',
            cor: '#74bc8c',
            valor: 150000,
            percentual: 75,
            subItens: const [],
          ),
        ],
        receitas: const [],
        evolucaoDespesas: evolucaoVazia,
        evolucaoReceitas: evolucaoVazia,
      );

      final motor = _MotorIaFalso(
        resposta: '• Mês bem equilibrado com saldo positivo de R\$ 3.000,00.',
      );
      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 6000000000,
            availRamBytes: 3000000000,
            freeStorageBytes: 5000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
        motor: motor,
      );
      await assistente.carregar();

      // Desligado por padrão -> usa fallback determinístico sem chamar motor
      final fallback = await assistente.explicarMes(rel, ano: 2026, mes: 12);
      expect(fallback.usouIaLocal, isFalse);
      expect(fallback.texto, contains('Moradia'));
      expect(motor.chamadasGerar, 0);

      // Ativando modelo local -> usa resposta do motor offline
      await assistente.definirModeloLocalAtivo(true);
      final comIa = await assistente.explicarMes(rel, ano: 2026, mes: 12);
      expect(comIa.usouIaLocal, isTrue);
      expect(motor.chamadasGerar, 1);
    });

    test('interpretarTextoInteligente refina categoria via JSON do motor local', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final motor = _MotorIaFalso(
        resposta: '{"descricao": "Presente aniversário", "categoria": "Lazer"}',
      );
      final assistente = AssistenteLocal(
        repo,
        detector: _DetectorFalso(
          const CapacidadeDispositivo(
            totalRamBytes: 6000000000,
            availRamBytes: 3000000000,
            freeStorageBytes: 5000000000,
            isLowRamDevice: false,
            is64Bit: true,
            android: true,
          ),
        ),
        motor: motor,
      );
      await assistente.carregar();
      await assistente.definirModeloLocalAtivo(true);

      final rascunho = await assistente.interpretarTextoInteligente(
        'presente da tia 120',
        tipoPadrao: TipoLancamento.despesa,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 77,
            nome: 'Lazer',
            tipo: TipoCategoria.despesa,
            icone: 'bi-gift',
            cor: '#f082ac',
          ),
        ],
        contas: const [],
        cartoes: const [],
      );

      expect(rascunho.valorCentavos, 12000);
      expect(rascunho.categoriaId, 77);
      expect(motor.chamadasGerar, 1);
    });

    test('explicarCartoes calcula previa de vencimento e melhor dia de compra', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(repo);
      final previa = AssistenteLocal.previaVencimentoCartao(
        diaFechamento: 15,
        diaVencimento: 25,
        hoje: DateTime(2026, 12, 7),
      );
      expect(previa, contains('Dezembro'));
      expect(previa, contains('25/12'));
      expect(previa, contains('dia 16'));

      final exp = await assistente.explicarCartoes(
        [Cartao(id: 1, nome: 'Nubank', diaFechamento: 15, diaVencimento: 25)],
        hoje: DateTime(2026, 12, 7),
      );
      expect(exp.usouIaLocal, isFalse);
      expect(exp.texto, contains('Nubank'));
      expect(exp.texto, contains('dia 16'));
    });

    test('analisarCategorias sugere apenas categorias que ainda nao existem', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(repo);
      final analise = await assistente.analisarCategorias(
        [
          Categoria(
            id: 1,
            nome: 'Saúde',
            tipo: TipoCategoria.despesa,
            icone: 'bi-heart-pulse',
            cor: '#ee7674',
          ),
        ],
        tipo: TipoCategoria.despesa,
      );

      expect(analise.sugestoes, isNotEmpty);
      expect(
        analise.sugestoes.any((s) => s.nome.toLowerCase() == 'saúde'),
        isFalse,
      );
      expect(analise.explicacao, contains('categorias principais'));
    });

    test('analisarCategorias sugere subcategorias para Carro sem repetir existentes', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(repo);
      final analise = await assistente.analisarCategorias(
        [
          Categoria(
            id: 30,
            nome: 'Carro',
            tipo: TipoCategoria.despesa,
            icone: 'bi-car-front',
            cor: '#6baed6',
          ),
          Categoria(
            id: 31,
            nome: 'Combustível',
            tipo: TipoCategoria.despesa,
            icone: 'bi-fuel-pump',
            cor: '#6baed6',
            paiId: 30,
          ),
        ],
        tipo: TipoCategoria.despesa,
      );

      final nomesSubs = analise.sugestoesSubcategorias
          .map((s) => s.nome)
          .toList();
      expect(nomesSubs, containsAll(['Manutenção', 'Seguro', 'IPVA']));
      expect(nomesSubs, isNot(contains('Combustível')));
      expect(
        analise.sugestoesSubcategorias.every((s) => s.paiId == 30),
        isTrue,
      );
    });
  });

  group('Leitura de cupom/comprovante (OCR: a vista vs parcelado)', () {
    test('identifica compra parcelada no cartao de credito com estabelecimento e data', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        leitorComprovante: _LeitorFalso(),
      );
      await assistente.carregar();
      expect(assistente.leituraCupomDisponivel, isTrue);

      await assistente.definirLeituraCupomAtiva(false);
      expect(assistente.leituraCupomDisponivel, isFalse);

      const cupomParcelado = '''
Ula ga...
DANFE NFC-E
DROGARIA SAO PAULO LTDA
CNPJ: 12.345.678/0001-99
RUA DAS FLORES 123
DATA EMISSAO: 07/12/2026 14:22
002 PROTETOR SOLAR R\$ 95,10
SUBTOTAL
VALOR A PAGAR
R\$ 240, 00
FORMA DE PAGAMENTO:
CARTAO DE CREDITO PARCELADO 3X
''';

      final res = await assistente.interpretarTextoComprovante(
        cupomParcelado,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 5,
            nome: 'Saúde',
            tipo: TipoCategoria.despesa,
            icone: 'bi-heart-pulse',
            cor: '#ee7674',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Conta Corrente')],
        cartoes: [Cartao(id: 9, nome: 'Nubank')],
      );

      expect(res.modalidade, ModalidadePagamentoCupom.parcelado);
      expect(res.rascunho.parcelas, 3);
      expect(res.rascunho.valorCentavos, 24000);
      expect(res.rascunho.data, DateTime(2026, 12, 7));
      expect(res.rascunho.origemChave, 'cartao:9');
      expect(res.rascunho.categoriaId, 5);
      expect(res.rascunho.descricao, 'Drogaria sao paulo ltda');
    });

    test('identifica compra paga a vista no debito/pix usando conta', () async {
      final (db, repo) = await _abrirBancoEmMemoria();
      addTearDown(db.close);

      final assistente = AssistenteLocal(
        repo,
        leitorComprovante: _LeitorFalso(),
      );

      const cupomAVista = '''
CUPOM FISCAL ELETRONICO
SUPERMERCADO BOM PRECO
06/12/2026
TOTAL R\$ 158,9OF1
CARTAO DE DEBITO A VISTA
''';

      final res = await assistente.interpretarTextoComprovante(
        cupomAVista,
        hoje: DateTime(2026, 12, 7),
        categorias: [
          Categoria(
            id: 8,
            nome: 'Alimentação',
            tipo: TipoCategoria.despesa,
            icone: 'bi-cart3',
            cor: '#74bc8c',
          ),
        ],
        contas: [Conta(id: 1, nome: 'Conta Corrente')],
        cartoes: [Cartao(id: 9, nome: 'Nubank')],
      );

      expect(res.modalidade, ModalidadePagamentoCupom.aVista);
      expect(res.rascunho.parcelas, isNull);
      expect(res.rascunho.valorCentavos, 15890);
      expect(res.rascunho.data, DateTime(2026, 12, 6));
      expect(res.rascunho.origemChave, 'conta:1');
      expect(res.rascunho.categoriaId, 8);
    });
  });
}
