enum TipoLancamento {
  despesa(1, 'Despesa'),
  receita(2, 'Receita'),
  transferencia(3, 'Transferência');

  const TipoLancamento(this.valor, this.nome);
  final int valor;
  final String nome;

  static TipoLancamento deValor(int v) =>
      TipoLancamento.values.firstWhere((t) => t.valor == v);

  /// Nome usado no JSON de backup (igual ao enum do sistema web).
  String get nomeBackup => switch (this) {
        TipoLancamento.despesa => 'Despesa',
        TipoLancamento.receita => 'Receita',
        TipoLancamento.transferencia => 'Transferencia',
      };

  static TipoLancamento deNomeBackup(String n) =>
      TipoLancamento.values.firstWhere((t) => t.nomeBackup == n);
}

enum TipoCategoria {
  despesa(1, 'Despesa'),
  receita(2, 'Receita');

  const TipoCategoria(this.valor, this.nome);
  final int valor;
  final String nome;

  static TipoCategoria deValor(int v) =>
      TipoCategoria.values.firstWhere((t) => t.valor == v);

  static TipoCategoria deNomeBackup(String n) =>
      TipoCategoria.values.firstWhere((t) => t.nome == n);
}

class Usuario {
  Usuario({required this.nomeExibicao, required this.email});
  String nomeExibicao;
  String email;
}

class Conta {
  Conta({this.id, required this.nome, this.saldoInicial = 0, this.arquivada = false});
  int? id;
  String nome;
  int saldoInicial; // centavos
  bool arquivada;

  factory Conta.deMapa(Map<String, Object?> m) => Conta(
        id: m['id'] as int,
        nome: m['nome'] as String,
        saldoInicial: m['saldo_inicial'] as int,
        arquivada: m['arquivada'] == 1,
      );

  Map<String, Object?> paraMapa() => {
        'nome': nome,
        'saldo_inicial': saldoInicial,
        'arquivada': arquivada ? 1 : 0,
      };
}

class Cartao {
  Cartao({this.id, required this.nome, this.cor = '#f97316', this.arquivado = false});
  int? id;
  String nome;
  String cor;
  bool arquivado;

  factory Cartao.deMapa(Map<String, Object?> m) => Cartao(
        id: m['id'] as int,
        nome: m['nome'] as String,
        cor: m['cor'] as String,
        arquivado: m['arquivado'] == 1,
      );

  Map<String, Object?> paraMapa() => {
        'nome': nome,
        'cor': cor,
        'arquivado': arquivado ? 1 : 0,
      };
}

class Categoria {
  Categoria({
    this.id,
    required this.nome,
    required this.tipo,
    this.icone = 'bi-tag',
    this.cor = '#6366f1',
    this.paiId,
    this.arquivada = false,
    this.ehPadrao = false,
  });
  int? id;
  String nome;
  TipoCategoria tipo;
  String icone;
  String cor;
  int? paiId;
  bool arquivada;
  bool ehPadrao;
  List<Categoria> subcategorias = [];

  factory Categoria.deMapa(Map<String, Object?> m) => Categoria(
        id: m['id'] as int,
        nome: m['nome'] as String,
        tipo: TipoCategoria.deValor(m['tipo'] as int),
        icone: m['icone'] as String,
        cor: m['cor'] as String,
        paiId: m['pai_id'] as int?,
        arquivada: m['arquivada'] == 1,
        ehPadrao: m['eh_padrao'] == 1,
      );

  Map<String, Object?> paraMapa() => {
        'nome': nome,
        'tipo': tipo.valor,
        'icone': icone,
        'cor': cor,
        'pai_id': paiId,
        'arquivada': arquivada ? 1 : 0,
        'eh_padrao': ehPadrao ? 1 : 0,
      };
}

class Lancamento {
  Lancamento({
    this.id,
    this.descricao = '',
    this.valor = 0,
    DateTime? data,
    this.tipo = TipoLancamento.despesa,
    this.contaId,
    this.cartaoId,
    this.categoriaId,
    this.contaDestinoId,
    this.cartaoDestinoId,
    this.observacao,
    this.confirmado = true,
    this.despesaFixa = false,
    this.parcelas,
  }) : data = data ?? DateTime.now();

  int? id;
  String descricao;
  int valor; // centavos
  DateTime data;
  TipoLancamento tipo;
  int? contaId;
  int? cartaoId;
  int? categoriaId;
  int? contaDestinoId;
  int? cartaoDestinoId;
  String? observacao;
  bool confirmado;
  bool despesaFixa;
  int? parcelas;

  Lancamento copiar() => Lancamento(
        id: id,
        descricao: descricao,
        valor: valor,
        data: data,
        tipo: tipo,
        contaId: contaId,
        cartaoId: cartaoId,
        categoriaId: categoriaId,
        contaDestinoId: contaDestinoId,
        cartaoDestinoId: cartaoDestinoId,
        observacao: observacao,
        confirmado: confirmado,
        despesaFixa: despesaFixa,
        parcelas: parcelas,
      );

  factory Lancamento.deMapa(Map<String, Object?> m) => Lancamento(
        id: m['id'] as int,
        descricao: m['descricao'] as String,
        valor: m['valor'] as int,
        data: DateTime.parse(m['data'] as String),
        tipo: TipoLancamento.deValor(m['tipo'] as int),
        contaId: m['conta_id'] as int?,
        cartaoId: m['cartao_id'] as int?,
        categoriaId: m['categoria_id'] as int?,
        contaDestinoId: m['conta_destino_id'] as int?,
        cartaoDestinoId: m['cartao_destino_id'] as int?,
        observacao: m['observacao'] as String?,
        confirmado: m['confirmado'] == 1,
        despesaFixa: m['despesa_fixa'] == 1,
        parcelas: m['parcelas'] as int?,
      );

  Map<String, Object?> paraMapa() => {
        'descricao': descricao,
        'valor': valor,
        'data': formatarDataIso(data),
        'tipo': tipo.valor,
        'conta_id': contaId,
        'cartao_id': cartaoId,
        'categoria_id': categoriaId,
        'conta_destino_id': contaDestinoId,
        'cartao_destino_id': cartaoDestinoId,
        'observacao': observacao,
        'confirmado': confirmado ? 1 : 0,
        'despesa_fixa': despesaFixa ? 1 : 0,
        'parcelas': parcelas,
      };
}

String formatarDataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Item exibido na lista de lançamentos.
class LancamentoItem {
  LancamentoItem({
    required this.lancamento,
    required this.icone,
    required this.cor,
    this.contaNome,
    this.destinoNome,
    this.subDescricao,
  });
  final Lancamento lancamento;
  final String icone;
  final String cor;
  final String? contaNome;
  final String? destinoNome;
  final String? subDescricao;
}

class ResumoMensal {
  ResumoMensal({
    this.saldoAnterior = 0,
    this.receitaRealizada = 0,
    this.receitaPrevista = 0,
    this.despesaRealizada = 0,
    this.despesaPrevista = 0,
  });
  final int saldoAnterior;
  final int receitaRealizada;
  final int receitaPrevista;
  final int despesaRealizada;
  final int despesaPrevista;

  int get saldo => saldoAnterior + receitaRealizada - despesaRealizada;
  int get previsto => saldoAnterior + receitaPrevista - despesaPrevista;
}

class LancamentosMes {
  LancamentosMes({required this.itens, required this.resumo});
  final List<LancamentoItem> itens;
  final ResumoMensal resumo;
}

// ---- Relatórios ----

class RelLancamento {
  RelLancamento(this.descricao, this.valor);
  final String descricao;
  final int valor;
}

class RelSubItem {
  RelSubItem({
    this.id,
    required this.nome,
    required this.icone,
    required this.cor,
    required this.valor,
    this.ehCategoriaPai = false,
    required this.lancamentos,
  });
  final int? id;
  final String nome;
  final String icone;
  final String cor;
  final int valor;
  final bool ehCategoriaPai;
  final List<RelLancamento> lancamentos;
}

class RelCategoria {
  RelCategoria({
    required this.id,
    required this.nome,
    required this.icone,
    required this.cor,
    required this.valor,
    required this.percentual,
    required this.subItens,
  });
  final int id;
  final String nome;
  final String icone;
  final String cor;
  final int valor;
  final double percentual;
  final List<RelSubItem> subItens;
}

class RelSerie {
  RelSerie(this.nome, this.cor, this.valores);
  final String nome;
  final String cor;
  final List<int> valores;
}

class RelGrafico {
  RelGrafico(this.labels, this.series);
  final List<String> labels;
  final List<RelSerie> series;
}

class RelEvolucao {
  RelEvolucao(this.diario, this.semanal, this.mensal);
  final RelGrafico diario;
  final RelGrafico semanal;
  final RelGrafico mensal;
}

class RelFiltros {
  RelFiltros({this.categoriaPaiId, this.subCategoriaId, this.cartaoId, this.confirmado});
  int? categoriaPaiId;
  int? subCategoriaId;
  int? cartaoId;

  /// null = todos; true = pago; false = pendente.
  bool? confirmado;
}

class Relatorio {
  Relatorio({
    required this.despesas,
    required this.receitas,
    required this.totalDespesas,
    required this.totalReceitas,
    required this.evolucaoDespesas,
    required this.evolucaoReceitas,
  });
  final List<RelCategoria> despesas;
  final List<RelCategoria> receitas;
  final int totalDespesas;
  final int totalReceitas;
  final RelEvolucao evolucaoDespesas;
  final RelEvolucao evolucaoReceitas;

  int get saldoLiquido => totalReceitas - totalDespesas;
}
