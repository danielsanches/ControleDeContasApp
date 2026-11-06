import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models.dart';
import 'banco.dart';
import 'repositorio.dart';

/// Backup em JSON, no mesmo formato (versão 1) exportado pelo sistema web.
class BackupServico {
  BackupServico(this.db);
  final Database db;

  static double _paraDecimal(int centavos) => centavos / 100;
  static int _paraCentavos(num valor) => (valor * 100).round();

  Future<String> exportar() async {
    final usuario = await Repositorio(db).obterUsuario();
    final contas = (await db.query('contas')).map(Conta.deMapa).toList();
    final cartoes = (await db.query('cartoes')).map(Cartao.deMapa).toList();
    final categorias = (await db.query('categorias'))
        .map(Categoria.deMapa)
        .toList();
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
    String? categoria(int? id) =>
        nome<Categoria>(categorias, id, (c) => c.id!, (c) => c.nome);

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
          {
            // Com "(n/total)", como no sistema web e no conversor de planilha.
            'descricao': l.descricaoExibicao,
            'valor': _paraDecimal(l.valor),
            'data': '${formatarDataIso(l.data)}T00:00:00',
            'tipo': l.tipo.nomeBackup,
            'contaNome': conta(l.contaId),
            'cartaoNome': cartao(l.cartaoId),
            'categoriaNome': categoria(l.categoriaId),
            'observacao': l.observacao,
            'confirmado': l.confirmado,
            'despesaFixa': l.despesaFixa,
            'parcelas': l.parcelas,
            'fatura': l.fatura == null ? null : formatarDataIso(l.fatura!),
            'serie': l.serie,
          },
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

  /// Substitui todos os dados atuais pelos do arquivo.
  Future<void> restaurar(String json) async {
    final Map<String, dynamic> dados;
    try {
      dados = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      throw RegraNegocioException('Arquivo de backup inválido.');
    }
    if (dados['versao'] != 1) {
      throw RegraNegocioException('Versão de backup não suportada.');
    }

    final usuario = dados['usuario'] as Map<String, dynamic>?;

    await db.transaction((txn) async {
      await txn.delete('lancamentos');
      await txn.delete('recorrencias_excluidas');
      await txn.delete('categorias');
      await txn.delete('cartoes');
      await txn.delete('contas');

      if (usuario != null) {
        await txn.update('usuario', {
          'nome_exibicao': usuario['nomeExibicao'] ?? 'Usuário',
          'email': usuario['email'] ?? '',
        });
      }

      final contas = <String, int>{};
      for (final c in (dados['contas'] as List? ?? [])) {
        contas[c['nome']] = await txn.insert(
          'contas',
          Conta(
            nome: c['nome'],
            saldoInicial: _paraCentavos(c['saldoInicial'] ?? 0),
            arquivada: c['arquivada'] == true,
          ).paraMapa(),
        );
      }

      final cartoes = <String, int>{};
      for (final c in (dados['cartoes'] as List? ?? [])) {
        cartoes[c['nome']] = await txn.insert(
          'cartoes',
          Cartao(
            nome: c['nome'],
            cor: c['corIcone'] ?? '#f97316',
            arquivado: c['arquivado'] == true,
            diaFechamento: c['diaFechamento'],
            diaVencimento: c['diaVencimento'],
          ).paraMapa(),
        );
      }

      final categorias = <String, int>{};
      final listaCats = (dados['categorias'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      Categoria deJson(Map<String, dynamic> c, int? paiId) => Categoria(
        nome: c['nome'],
        tipo: TipoCategoria.deNomeBackup(c['tipo']),
        icone: c['icone'] ?? 'bi-tag',
        cor: c['corIcone'] ?? '#6366f1',
        paiId: paiId,
        arquivada: c['arquivada'] == true,
        ehPadrao: c['ehPadrao'] == true,
      );
      for (final c in listaCats.where((c) => c['categoriaPaiNome'] == null)) {
        categorias[c['nome']] = await txn.insert(
          'categorias',
          deJson(c, null).paraMapa(),
        );
      }
      for (final c in listaCats.where((c) => c['categoriaPaiNome'] != null)) {
        final paiId = categorias[c['categoriaPaiNome']];
        categorias[c['nome']] = await txn.insert(
          'categorias',
          deJson(c, paiId).paraMapa(),
        );
      }

      int? achar(Map<String, int> mapa, dynamic nome) =>
          nome == null ? null : mapa[nome];

      for (final l
          in (dados['lancamentos'] as List? ?? [])
              .cast<Map<String, dynamic>>()) {
        // Transferências (sistema web antigo) não existem mais; não afetam totais.
        if (l['tipo'] == 'Transferencia') continue;
        final data = DateTime.parse(l['data'] as String);
        // Backup deste app traz a série: separa já o "(n/total)". Sem ela
        // (versões antigas, sistema web, conversor), [Banco.atribuirSeries]
        // agrupa depois.
        final serie = l['serie'] as int?;
        final (descricao, parcela) = serie == null
            ? (l['descricao'] as String, null)
            : separarParcela(l['descricao'] as String, l['parcelas'] as int?);
        await txn.insert(
          'lancamentos',
          Lancamento(
            descricao: descricao,
            parcela: parcela,
            serie: serie,
            valor: _paraCentavos(l['valor']),
            data: DateTime(data.year, data.month, data.day),
            tipo: TipoLancamento.deNomeBackup(l['tipo']),
            contaId: achar(contas, l['contaNome']),
            cartaoId: achar(cartoes, l['cartaoNome']),
            categoriaId: achar(categorias, l['categoriaNome']),
            observacao: l['observacao'],
            confirmado: l['confirmado'] != false,
            despesaFixa: l['despesaFixa'] == true,
            parcelas: l['parcelas'],
            fatura: l['fatura'] == null
                ? null
                : DateTime.parse(l['fatura'] as String),
          ).paraMapa(),
        );
      }

      for (final e
          in (dados['recorrenciasExcluidas'] as List? ?? [])
              .cast<Map<String, dynamic>>()) {
        await txn.insert('recorrencias_excluidas', {
          'serie': e['serie'],
          'mes': e['mes'],
          'proximos': e['proximos'] == true ? 1 : 0,
        });
      }
      await Banco.atribuirSeries(txn);
    });
  }
}
