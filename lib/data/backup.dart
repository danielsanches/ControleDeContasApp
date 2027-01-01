import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'banco.dart';
import 'repositorio.dart';

/// Backup em JSON, no mesmo formato (versão 1) exportado pelo sistema web.
class BackupServico {
  BackupServico(this.db);
  final Database db;

  static const _mensagemInvalido = 'Arquivo de backup inválido ou corrompido.';

  static Never _invalido() => throw RegraNegocioException(_mensagemInvalido);

  static double _paraDecimal(int centavos) => centavos / 100;
  static int _paraCentavos(num valor) => (valor * 100).round();

  Future<String> exportar() async {
    final usuario = await Repositorio(db).obterUsuario();
    final contas = (await db.query('contas')).map(Conta.deMapa).toList();
    final cartoes = (await db.query('cartoes')).map(Cartao.deMapa).toList();
    final categorias = (await db.query('categorias'))
        .map(Categoria.deMapa)
        .toList();
    final catsPorId = {for (final c in categorias) c.id!: c};
    final lancamentos = (await db.query(
      'lancamentos',
      orderBy: 'id',
    )).map(Lancamento.deMapa).toList();
    final excluidas = await db.query('recorrencias_excluidas');

    String? nome<T>(
      Iterable<T> itens,
      int? id,
      int Function(T) idDe,
      String Function(T) nomeDe,
    ) {
      if (id == null) return null;
      for (final i in itens) {
        if (idDe(i) == id) return nomeDe(i);
      }
      return null;
    }

    String? conta(int? id) =>
        nome<Conta>(contas, id, (c) => c.id!, (c) => c.nome);
    String? cartao(int? id) =>
        nome<Cartao>(cartoes, id, (c) => c.id!, (c) => c.nome);
    String? categoria(int? id) {
      if (id == null) return null;
      return catsPorId[id]?.nome;
    }

    final mapa = {
      'versao': 1,
      'exportadoEm': DateTime.now().toUtc().toIso8601String(),
      'usuario': {
        'nomeUsuario': 'usuario',
        'nomeExibicao': usuario.nomeExibicao,
        'email': usuario.email,
      },
      'contas': [
        for (final c in contas)
          {
            'nome': c.nome,
            'saldoInicial': _paraDecimal(c.saldoInicial),
            'arquivada': c.arquivada,
          },
      ],
      'cartoes': [
        for (final c in cartoes)
          {
            'nome': c.nome,
            'corIcone': c.cor,
            'arquivado': c.arquivado,
            'diaFechamento': c.diaFechamento,
            'diaVencimento': c.diaVencimento,
          },
      ],
      'categorias': [
        for (final c in categorias)
          {
            'nome': c.nome,
            'tipo': c.tipo.nome,
            'icone': c.icone,
            'corIcone': c.cor,
            'categoriaPaiNome': categoria(c.paiId),
            'arquivada': c.arquivada,
            'ehPadrao': c.ehPadrao,
          },
      ],
      'lancamentos': [
        for (final l in lancamentos)
          () {
            final cat = l.categoriaId == null ? null : catsPorId[l.categoriaId];
            final pai = cat?.paiId == null ? null : catsPorId[cat!.paiId];
            return {
              // Com "(n/total)", como no sistema web e no conversor de planilha.
              'descricao': l.descricaoExibicao,
              'valor': _paraDecimal(l.valor),
              'data': '${formatarDataIso(l.data)}T00:00:00',
              'tipo': l.tipo.nomeBackup,
              'contaNome': conta(l.contaId),
              'cartaoNome': cartao(l.cartaoId),
              'categoriaNome': cat?.nome,
              // Campos opcionais para desambiguar categorias homônimas.
              'categoriaTipo': cat?.tipo.nome,
              'categoriaPaiNome': pai?.nome,
              'observacao': l.observacao,
              'confirmado': l.confirmado,
              'despesaFixa': l.despesaFixa,
              'parcelas': l.parcelas,
              'fatura': l.fatura == null ? null : formatarDataIso(l.fatura!),
              'serie': l.serie,
            };
          }(),
      ],
      // Meses excluídos de lançamentos fixos (só deste app).
      'recorrenciasExcluidas': [
        for (final e in excluidas)
          {
            'serie': e['serie'],
            'mes': e['mes'],
            'proximos': e['proximos'] == 1,
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(mapa);
  }

  static Map<String, dynamic> _mapa(dynamic valor) {
    if (valor is Map<String, dynamic>) return valor;
    _invalido();
  }

  static List<Map<String, dynamic>> _listaMapas(dynamic valor) {
    if (valor == null) return const [];
    if (valor is! List) _invalido();
    return [for (final item in valor) _mapa(item)];
  }

  static String _nomeObrigatorio(dynamic valor) {
    if (valor is! String || valor.trim().isEmpty) _invalido();
    return valor;
  }

  static String? _textoOpcional(dynamic valor) {
    if (valor == null) return null;
    if (valor is! String) _invalido();
    return valor;
  }

  static bool _boolOpcional(dynamic valor, {required bool padrao}) {
    if (valor == null) return padrao;
    if (valor is! bool) _invalido();
    return valor;
  }

  static int? _inteiroOpcional(dynamic valor, {int? min, int? max}) {
    if (valor == null) return null;
    if (valor is! int) _invalido();
    if ((min != null && valor < min) || (max != null && valor > max)) {
      _invalido();
    }
    return valor;
  }

  static int _centavosSaldo(dynamic valor) {
    if (valor == null) return 0;
    if (valor is! num || !valor.isFinite) _invalido();
    return _paraCentavos(valor);
  }

  static int _centavosPositivo(dynamic valor) {
    if (valor is! num || !valor.isFinite) _invalido();
    final centavos = _paraCentavos(valor);
    if (centavos <= 0) _invalido();
    return centavos;
  }

  static DateTime _data(dynamic valor) {
    if (valor is! String) _invalido();
    final data = DateTime.tryParse(valor);
    if (data == null) _invalido();
    return DateTime(data.year, data.month, data.day);
  }

  static DateTime? _dataOpcional(dynamic valor) =>
      valor == null ? null : _data(valor);

  static TipoCategoria _tipoCategoriaBackup(dynamic valor) {
    if (valor is! String) _invalido();
    return switch (valor) {
      'Despesa' => TipoCategoria.despesa,
      'Receita' => TipoCategoria.receita,
      _ => _invalido(),
    };
  }

  static TipoLancamento _tipoLancamentoBackup(dynamic valor) {
    if (valor is! String) _invalido();
    return switch (valor) {
      'Despesa' => TipoLancamento.despesa,
      'Receita' => TipoLancamento.receita,
      _ => _invalido(),
    };
  }

  /// Substitui todos os dados atuais pelos do arquivo.
  Future<void> restaurar(String json) async {
    try {
      await _restaurar(json);
    } on RegraNegocioException {
      rethrow;
    } catch (_) {
      throw RegraNegocioException(_mensagemInvalido);
    }
  }

  Future<void> _restaurar(String json) async {
    final Map<String, dynamic> dados;
    try {
      final decodificado = jsonDecode(json);
      if (decodificado is! Map<String, dynamic>) _invalido();
      dados = decodificado;
    } on RegraNegocioException {
      rethrow;
    } catch (_) {
      _invalido();
    }

    final versao = dados['versao'];
    if (versao != 1) {
      if (versao is int) {
        throw RegraNegocioException('Versão de backup não suportada.');
      }
      _invalido();
    }

    // Valida e normaliza tudo antes de mexer no banco.
    final usuarioRaw = dados['usuario'];
    final usuario = usuarioRaw == null ? null : _mapa(usuarioRaw);
    final nomeExibicaoUsuario = usuario == null
        ? null
        : (_textoOpcional(usuario['nomeExibicao']) ?? 'Usuário');
    final emailUsuario = usuario == null
        ? null
        : (_textoOpcional(usuario['email']) ?? '');

    final contasDados = <({String nome, int saldoInicial, bool arquivada})>[];
    for (final c in _listaMapas(dados['contas'])) {
      contasDados.add((
        nome: _nomeObrigatorio(c['nome']),
        saldoInicial: _centavosSaldo(c['saldoInicial']),
        arquivada: _boolOpcional(c['arquivada'], padrao: false),
      ));
    }
    final nomesContas = {for (final c in contasDados) c.nome};

    final cartoesDados =
        <
          ({
            String nome,
            String cor,
            bool arquivado,
            int? diaFechamento,
            int? diaVencimento,
          })
        >[];
    for (final c in _listaMapas(dados['cartoes'])) {
      cartoesDados.add((
        nome: _nomeObrigatorio(c['nome']),
        cor: _textoOpcional(c['corIcone']) ?? '#f97316',
        arquivado: _boolOpcional(c['arquivado'], padrao: false),
        diaFechamento: _inteiroOpcional(c['diaFechamento'], min: 1, max: 31),
        diaVencimento: _inteiroOpcional(c['diaVencimento'], min: 1, max: 31),
      ));
    }
    final nomesCartoes = {for (final c in cartoesDados) c.nome};

    final categoriasDados =
        <
          ({
            String nome,
            TipoCategoria tipo,
            String icone,
            String cor,
            String? paiNome,
            bool arquivada,
            bool ehPadrao,
          })
        >[];
    for (final c in _listaMapas(dados['categorias'])) {
      categoriasDados.add((
        nome: _nomeObrigatorio(c['nome']),
        tipo: _tipoCategoriaBackup(c['tipo']),
        icone: _textoOpcional(c['icone']) ?? 'bi-tag',
        cor: _textoOpcional(c['corIcone']) ?? '#6366f1',
        paiNome: _textoOpcional(c['categoriaPaiNome']),
        arquivada: _boolOpcional(c['arquivada'], padrao: false),
        ehPadrao: _boolOpcional(c['ehPadrao'], padrao: false),
      ));
    }
    final catIdxPorChave = <(TipoCategoria, String, String), int>{};
    for (var i = 0; i < categoriasDados.length; i++) {
      final c = categoriasDados[i];
      final chave = (c.tipo, c.paiNome ?? '', c.nome);
      if (catIdxPorChave.containsKey(chave)) _invalido();
      catIdxPorChave[chave] = i;
    }
    for (final c in categoriasDados.where((c) => c.paiNome != null)) {
      if (!catIdxPorChave.containsKey((c.tipo, '', c.paiNome!))) _invalido();
    }

    int? resolverCategoria(Map<String, dynamic> l, TipoLancamento tipo) {
      final nome = _textoOpcional(l['categoriaNome']);
      if (nome == null) return null;
      if (nome.trim().isEmpty) _invalido();
      final paiNome = _textoOpcional(l['categoriaPaiNome']);
      final tipoRaw = l['categoriaTipo'];
      if (tipoRaw != null) {
        final tipoCat = _tipoCategoriaBackup(tipoRaw);
        final idx = catIdxPorChave[(tipoCat, paiNome ?? '', nome)];
        if (idx == null) _invalido();
        return idx;
      }
      // Backups antigos não têm tipo/pai da categoria no lançamento.
      final tipoLanc = tipo == TipoLancamento.despesa
          ? TipoCategoria.despesa
          : TipoCategoria.receita;
      int? achouDoTipo;
      int? achouQualquer;
      for (var i = 0; i < categoriasDados.length; i++) {
        final c = categoriasDados[i];
        if (c.nome != nome) continue;
        achouQualquer ??= i;
        if (c.tipo == tipoLanc) {
          achouDoTipo = i;
          break;
        }
      }
      final idx = achouDoTipo ?? achouQualquer;
      if (idx == null) _invalido();
      return idx;
    }

    final lancamentosDados =
        <
          ({
            String descricao,
            int? parcela,
            int? serie,
            int valor,
            DateTime data,
            TipoLancamento tipo,
            String? contaNome,
            String? cartaoNome,
            int? categoriaIdx,
            String? observacao,
            bool confirmado,
            bool despesaFixa,
            int? parcelas,
            DateTime? fatura,
          })
        >[];
    for (final l in _listaMapas(dados['lancamentos'])) {
      final tipoRaw = l['tipo'];
      if (tipoRaw is! String) _invalido();
      // Transferências (sistema web antigo) não existem mais; não afetam totais.
      if (tipoRaw == 'Transferencia') continue;
      final tipo = _tipoLancamentoBackup(tipoRaw);
      final descricaoRaw = l['descricao'];
      if (descricaoRaw is! String) _invalido();
      final valor = _centavosPositivo(l['valor']);
      final data = _data(l['data']);
      final contaNome = _textoOpcional(l['contaNome']);
      final cartaoNome = _textoOpcional(l['cartaoNome']);
      if (contaNome != null && !nomesContas.contains(contaNome)) _invalido();
      if (cartaoNome != null && !nomesCartoes.contains(cartaoNome)) _invalido();
      if (contaNome == null && cartaoNome == null) _invalido();
      final categoriaIdx = resolverCategoria(l, tipo);
      final observacao = _textoOpcional(l['observacao']);
      final confirmado = _boolOpcional(l['confirmado'], padrao: true);
      final despesaFixa = _boolOpcional(l['despesaFixa'], padrao: false);
      // O limite de 120 parcelas vale para criar pela UI/repositório; um
      // backup exportado deve restaurar mesmo com financiamentos longos.
      final parcelas = _inteiroOpcional(l['parcelas'], min: 1);
      final serie = _inteiroOpcional(l['serie'], min: 1);
      final fatura = _dataOpcional(l['fatura']);
      final (descricao, parcela) = serie == null
          ? (descricaoRaw, null)
          : separarParcela(descricaoRaw, parcelas);
      lancamentosDados.add((
        descricao: descricao,
        parcela: parcela,
        serie: serie,
        valor: valor,
        data: data,
        tipo: tipo,
        contaNome: contaNome,
        cartaoNome: cartaoNome,
        categoriaIdx: categoriaIdx,
        observacao: observacao,
        confirmado: confirmado,
        despesaFixa: despesaFixa,
        parcelas: parcelas,
        fatura: fatura,
      ));
    }

    final excluidasDados = <({int serie, String mes, bool proximos})>[];
    final regexMes = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
    for (final e in _listaMapas(dados['recorrenciasExcluidas'])) {
      final serie = _inteiroOpcional(e['serie'], min: 1);
      final mes = e['mes'];
      if (serie == null || mes is! String || !regexMes.hasMatch(mes)) {
        _invalido();
      }
      excluidasDados.add((
        serie: serie,
        mes: mes,
        proximos: _boolOpcional(e['proximos'], padrao: false),
      ));
    }

    await db.transaction((txn) async {
      await txn.delete('lancamentos');
      await txn.delete('recorrencias_excluidas');
      await txn.delete('categorias');
      await txn.delete('cartoes');
      await txn.delete('contas');

      if (usuario != null) {
        await txn.update('usuario', {
          'nome_exibicao': nomeExibicaoUsuario ?? 'Usuário',
          'email': emailUsuario ?? '',
        });
      }

      final contasIds = <String, int>{};
      if (contasDados.isNotEmpty) {
        final batch = txn.batch();
        for (final c in contasDados) {
          batch.insert(
            'contas',
            Conta(
              nome: c.nome,
              saldoInicial: c.saldoInicial,
              arquivada: c.arquivada,
            ).paraMapa(),
          );
        }
        final resultados = await batch.commit();
        for (var i = 0; i < contasDados.length; i++) {
          contasIds[contasDados[i].nome] = resultados[i] as int;
        }
      }

      final cartoesIds = <String, int>{};
      if (cartoesDados.isNotEmpty) {
        final batch = txn.batch();
        for (final c in cartoesDados) {
          batch.insert(
            'cartoes',
            Cartao(
              nome: c.nome,
              cor: c.cor,
              arquivado: c.arquivado,
              diaFechamento: c.diaFechamento,
              diaVencimento: c.diaVencimento,
            ).paraMapa(),
          );
        }
        final resultados = await batch.commit();
        for (var i = 0; i < cartoesDados.length; i++) {
          cartoesIds[cartoesDados[i].nome] = resultados[i] as int;
        }
      }

      final categoriaIds = List<int?>.filled(categoriasDados.length, null);
      Future<void> inserirCategorias({required bool pais}) async {
        final indices = <int>[
          for (var i = 0; i < categoriasDados.length; i++)
            if ((categoriasDados[i].paiNome == null) == pais) i,
        ];
        if (indices.isEmpty) return;
        final batch = txn.batch();
        for (final i in indices) {
          final c = categoriasDados[i];
          int? paiId;
          if (c.paiNome != null) {
            final paiIdx = catIdxPorChave[(c.tipo, '', c.paiNome!)];
            if (paiIdx == null) _invalido();
            paiId = categoriaIds[paiIdx];
          }
          batch.insert(
            'categorias',
            Categoria(
              nome: c.nome,
              tipo: c.tipo,
              icone: c.icone,
              cor: c.cor,
              paiId: paiId,
              arquivada: c.arquivada,
              ehPadrao: c.ehPadrao,
            ).paraMapa(),
          );
        }
        final resultados = await batch.commit();
        for (var k = 0; k < indices.length; k++) {
          categoriaIds[indices[k]] = resultados[k] as int;
        }
      }

      await inserirCategorias(pais: true);
      await inserirCategorias(pais: false);

      if (lancamentosDados.isNotEmpty) {
        final batch = txn.batch();
        for (final l in lancamentosDados) {
          batch.insert(
            'lancamentos',
            Lancamento(
              descricao: l.descricao,
              parcela: l.parcela,
              serie: l.serie,
              valor: l.valor,
              data: l.data,
              tipo: l.tipo,
              contaId: l.contaNome == null ? null : contasIds[l.contaNome],
              cartaoId: l.cartaoNome == null ? null : cartoesIds[l.cartaoNome],
              categoriaId: l.categoriaIdx == null
                  ? null
                  : categoriaIds[l.categoriaIdx!],
              observacao: l.observacao,
              confirmado: l.confirmado,
              despesaFixa: l.despesaFixa,
              parcelas: l.parcelas,
              fatura: l.fatura,
            ).paraMapa(),
          );
        }
        await batch.commit(noResult: true);
      }

      if (excluidasDados.isNotEmpty) {
        final batch = txn.batch();
        for (final e in excluidasDados) {
          batch.insert('recorrencias_excluidas', {
            'serie': e.serie,
            'mes': e.mes,
            'proximos': e.proximos ? 1 : 0,
          });
        }
        await batch.commit(noResult: true);
      }
      await Banco.atribuirSeries(txn);
    });
    Repositorio.invalidarCacheRecorrencias(db);
  }
}
