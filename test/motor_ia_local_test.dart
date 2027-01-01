import 'dart:io';

import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:contas_simples/data/motor_ia_nativo.dart';
import 'package:flutter_test/flutter_test.dart';

CapacidadeDispositivo _cap({required int avail}) => CapacidadeDispositivo(
  totalRamBytes: 8000000000,
  availRamBytes: avail,
  freeStorageBytes: 8000000000,
  isLowRamDevice: false,
  is64Bit: true,
  android: true,
);

void main() {
  group('G2: defesa contra bloco de raciocinio', () {
    const abreThink = '\u003cthink\u003e';
    const fechaThink = '\u003c/think\u003e';
    const abreCanal = '\u003c|channel\u003ethought';
    const fechaCanal = '\u003cchannel|\u003e';

    test('texto normal e preservado, inclusive pontuacao com reticencias', () {
      expect(
        removerBlocoRaciocinio('Gastou R\$ 100... tudo bem'),
        'Gastou R\$ 100... tudo bem',
      );
    });

    test('bloco de raciocinio no inicio e removido', () {
      expect(
        removerBlocoRaciocinio(
          '$abreThink pensando...$fechaThink\n• Despesas: R\$ 10,00',
        ),
        '• Despesas: R\$ 10,00',
      );
      expect(
        removerBlocoRaciocinio(
          '$abreCanal\npensando...\n$fechaCanal\n• Despesas: R\$ 10,00',
        ),
        '• Despesas: R\$ 10,00',
      );
    });

    test('bloco aberto, vazio ou tag no meio descarta a resposta', () {
      expect(removerBlocoRaciocinio('$abreThink cortado'), isNull);
      expect(removerBlocoRaciocinio('$abreThink só pensou$fechaThink'), isNull);
      expect(
        removerBlocoRaciocinio('texto $abreThink depois $fechaThink fim'),
        isNull,
      );
      expect(removerBlocoRaciocinio('$abreCanal sem fechar'), isNull);
      expect(removerBlocoRaciocinio('   '), isNull);
    });
  });

  group('G3: gate de memoria antes de carregar o modelo', () {
    test('limiar de RAM disponivel por modelo', () {
      final qwen = InfoModeloLocal.qwen35_2b;
      final gemma = InfoModeloLocal.gemma4_e2b;
      expect(
        memoriaSuficienteParaModelo(qwen, _cap(avail: 1999999999)),
        isFalse,
      );
      expect(
        memoriaSuficienteParaModelo(qwen, _cap(avail: 2000000000)),
        isTrue,
      );
      expect(
        memoriaSuficienteParaModelo(gemma, _cap(avail: 3499999999)),
        isFalse,
      );
      expect(
        memoriaSuficienteParaModelo(gemma, _cap(avail: 3500000000)),
        isTrue,
      );
    });

    Future<(Directory, File)> prepararPasta() async {
      final pasta = await Directory.systemTemp.createTemp('modelo_memoria');
      final modelos = Directory('${pasta.path}/modelos_ia');
      await modelos.create(recursive: true);
      final arquivo = File(
        '${modelos.path}/${InfoModeloLocal.qwen35_2b.arquivo}',
      );
      await arquivo.writeAsBytes([0, 0, 0, 0]);
      return (pasta, arquivo);
    }

    MotorIaNativo criarMotor(
      Directory pasta,
      Future<CapacidadeDispositivo> Function() sonda,
    ) => MotorIaNativo(
      modelo: InfoModeloLocal.qwen35_2b,
      url: Uri.parse('http://127.0.0.1:1/modelo'),
      tamanhoBytes: 4,
      sha256: 'x',
      pastaBase: () async => pasta,
      plataformaSuportada: true,
      memoriaDisponivel: sonda,
    );

    test('memoria abaixo do piso retorna null sem tentar carregar', () async {
      final (pasta, _) = await prepararPasta();
      addTearDown(() async {
        if (await pasta.exists()) await pasta.delete(recursive: true);
      });
      var sondas = 0;
      final motor = criarMotor(pasta, () async {
        sondas++;
        return _cap(avail: 1999999999);
      });
      await motor.inicializar();
      expect(motor.estado.value, EstadoModeloLocal.pronto);

      final resposta = await motor.gerarTexto(sistema: 's', prompt: 'p');
      expect(resposta, isNull);
      expect(sondas, 1);
      // Sem erro de inferencia: nem chegou ao LlamaEngine.load.
      expect(motor.ultimoErro, isNull);
    });

    test('memoria acima do piso passa pelo gate e segue para a carga', () async {
      final (pasta, _) = await prepararPasta();
      addTearDown(() async {
        if (await pasta.exists()) await pasta.delete(recursive: true);
      });
      var sondas = 0;
      final motor = criarMotor(pasta, () async {
        sondas++;
        return _cap(avail: 2000000000);
      });
      await motor.inicializar();
      expect(motor.estado.value, EstadoModeloLocal.pronto);

      final resposta = await motor.gerarTexto(sistema: 's', prompt: 'p');
      // O arquivo de teste nao e um GGUF valido: a carga falha e cai no null,
      // mas o gate foi atravessado (sonda chamada e erro de inferencia setado).
      expect(resposta, isNull);
      expect(sondas, 1);
      expect(motor.ultimoErro, isNotNull);
    });
  });
}
