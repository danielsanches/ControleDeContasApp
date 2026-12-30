import 'package:contas_simples/data/banco.dart';
import 'package:contas_simples/data/relatorio.dart';
import 'package:contas_simples/data/repositorio.dart';
import 'package:contas_simples/models.dart';
import 'package:contas_simples/viewmodel/cartao_mes_viewmodel.dart';
import 'package:contas_simples/viewmodel/contas_viewmodel.dart';
import 'package:contas_simples/viewmodel/lancamento_form_viewmodel.dart';
import 'package:contas_simples/viewmodel/lancamentos_viewmodel.dart';
import 'package:contas_simples/viewmodel/relatorios_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<({Repositorio repo, RelatorioServico relatorio, Database db})>
criarAmbiente() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 5,
      onCreate: (db, _) async {
        await Banco.criarEsquema(db);
        await Banco.semearPadrao(db, 'Daniel');
      },
    ),
  );
  return (repo: Repositorio(db), relatorio: RelatorioServico(db), db: db);
}

void main() {
  sqfliteFfiInit();

  test(
    'LancamentoFormViewModel calcula fatura do cartao e reseta Pago em criarOutra',
    () async {
      final env = await criarAmbiente();
      await env.repo.salvarCartao(
        Cartao(nome: 'Ourocard', diaFechamento: 30, diaVencimento: 10),
      );
      final cartao = (await env.repo.listarCartoes()).first;

      var notificacoes = 0;
      final vm = LancamentoFormViewModel(
        tipo: TipoLancamento.despesa,
        repo: env.repo,
        aoAlterarDados: () => notificacoes++,
        agora: () => DateTime(2026, 10, 15),
      );
      await vm.carregar();

      expect(vm.pronto, isTrue);
      expect(vm.confirmado, isFalse);

      vm.definirOrigem('cartao:${cartao.id}');
      expect(
        vm.textoMesCartao,
        'Será lançado em Novembro de 2026 (vencimento 10/11)',
      );

      vm.definirConfirmado(true);
      await vm.salvar(
        descricao: 'Supermercado',
        valorCentavos: 12500,
        criarOutra: true,
      );

      expect(notificacoes, 1);
      expect(vm.confirmado, isFalse);
      expect(vm.salvando, isFalse);

      vm.dispose();
      await env.db.close();
    },
  );

  test(
    'LancamentosViewModel recarrega automaticamente quando mudancas notifica',
    () async {
      final env = await criarAmbiente();
      final conta = (await env.repo.listarContas()).first;
      final mudancas = ValueNotifier<int>(0);

      final vm = LancamentosViewModel(
        repo: env.repo,
        mudancas: mudancas,
        referencia: DateTime(2026, 10, 1),
      );
      await vm.carregar();
      expect(vm.dados!.itens, isEmpty);

      await env.repo.salvarLancamento(
        Lancamento(
          descricao: 'Almoço',
          valor: 4500,
          data: DateTime(2026, 10, 5),
          contaId: conta.id,
          confirmado: true,
        ),
      );
      mudancas.value++;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(vm.dados!.itens, hasLength(1));
      expect(vm.dados!.itens.first.lancamento.descricao, 'Almoço');

      await vm.definirFiltro('inexistente');
      expect(vm.dados!.itens, isEmpty);

      vm.dispose();
      mudancas.dispose();
      await env.db.close();
    },
  );

  test(
    'CartaoMesViewModel paga fatura e desfaz pagamento notificando alteracao',
    () async {
      final env = await criarAmbiente();
      await env.repo.salvarCartao(Cartao(nome: 'Nubank'));
      final cartao = (await env.repo.listarCartoes()).first;
      await env.repo.salvarLancamento(
        Lancamento(
          descricao: 'Streaming',
          valor: 3990,
          data: DateTime(2026, 10, 8),
          cartaoId: cartao.id,
          confirmado: false,
        ),
      );

      final mudancas = ValueNotifier<int>(0);
      final vm = CartaoMesViewModel(
        cartao: cartao,
        ano: 2026,
        mes: 10,
        repo: env.repo,
        mudancas: mudancas,
        aoAlterarDados: () => mudancas.value++,
      );
      await vm.carregar();
      expect(vm.grupo!.pendentes, 1);

      final ids = await vm.pagarFatura();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ids, hasLength(1));
      expect(vm.grupo!.pendentes, 0);

      await vm.desfazerPagamento(ids);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(vm.grupo!.pendentes, 1);

      vm.dispose();
      mudancas.dispose();
      await env.db.close();
    },
  );

  test(
    'CartaoMesViewModel ordena compras mais recentes primeiro (data e id DESC)',
    () async {
      final env = await criarAmbiente();
      await env.repo.salvarCartao(Cartao(nome: 'Nubank'));
      final cartao = (await env.repo.listarCartoes()).first;

      Future<void> add(String descricao, DateTime data) =>
          env.repo.salvarLancamento(
            Lancamento(
              descricao: descricao,
              valor: 1000,
              data: data,
              cartaoId: cartao.id,
            ),
          );

      await add('Antiga', DateTime(2026, 10, 5));
      await add('Dia 10 primeira', DateTime(2026, 10, 10));
      await add('Dia 10 segunda', DateTime(2026, 10, 10));
      await add('Recente', DateTime(2026, 10, 20));

      final mudancas = ValueNotifier<int>(0);
      final vm = CartaoMesViewModel(
        cartao: cartao,
        ano: 2026,
        mes: 10,
        repo: env.repo,
        mudancas: mudancas,
        aoAlterarDados: () => mudancas.value++,
      );
      await vm.carregar();

      expect(
        vm.grupo!.itens.map((i) => i.lancamento.descricao).toList(),
        ['Recente', 'Dia 10 segunda', 'Dia 10 primeira', 'Antiga'],
      );

      // A tela geral de lançamentos permanece em ordem crescente.
      final geral = await env.repo.listarLancamentos(2026, 10, null);
      expect(
        geral.itens.map((i) => i.lancamento.descricao).toList(),
        ['Antiga', 'Dia 10 primeira', 'Dia 10 segunda', 'Recente'],
      );

      vm.dispose();
      mudancas.dispose();
      await env.db.close();
    },
  );

  test(
    'RelatoriosViewModel persiste baseCartao e alterna periodo/tipo',
    () async {
      final env = await criarAmbiente();
      final mudancas = ValueNotifier<int>(0);
      final vm = RelatoriosViewModel(
        repo: env.repo,
        relatorio: env.relatorio,
        mudancas: mudancas,
        referencia: DateTime(2026, 10, 1),
      );
      await vm.carregar();
      expect(vm.filtros.baseCartao, BaseCartao.fatura);

      await vm.definirBaseCartao(BaseCartao.compra);
      expect(vm.filtros.baseCartao, BaseCartao.compra);
      expect(
        await env.repo.obterPreferencia(RelatoriosViewModel.chaveBase),
        BaseCartao.compra.name,
      );

      vm.definirPeriodo('diario');
      expect(vm.periodo, 'diario');

      await vm.definirDespesas(false);
      expect(vm.despesas, isFalse);

      vm.dispose();
      mudancas.dispose();
      await env.db.close();
    },
  );

  test('ContasViewModel cria, arquiva e exclui conta sem montar UI', () async {
    final env = await criarAmbiente();
    final mudancas = ValueNotifier<int>(0);
    final vm = ContasViewModel(
      repo: env.repo,
      mudancas: mudancas,
      aoAlterarDados: () => mudancas.value++,
    );
    await vm.carregar();
    final inicial = vm.contas.length;

    await vm.salvar(Conta(nome: 'Poupança', saldoInicial: 10000));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(vm.contas.length, inicial + 1);

    final nova = vm.contas.firstWhere((c) => c.nome == 'Poupança');
    await vm.alternarArquivada(nova);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(vm.contas.firstWhere((c) => c.id == nova.id).arquivada, isTrue);

    await vm.excluir(nova);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(vm.contas.length, inicial);

    vm.dispose();
    mudancas.dispose();
    await env.db.close();
  });
}
