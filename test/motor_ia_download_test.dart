import 'dart:io';

import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:contas_simples/data/motor_ia_nativo.dart';
import 'package:flutter_test/flutter_test.dart';

/// Servidor local que imita o Hugging Face: redireciona para uma "CDN" e
/// derruba a conexão depois de [bytesPorConexao] bytes (como no aparelho).
class _ServidorInstavel {
  _ServidorInstavel(this.dados, {required this.bytesPorConexao});

  final List<int> dados;
  final int bytesPorConexao;
  final ranges = <String?>[];
  late HttpServer _servidor;

  Uri get url => Uri.parse('http://127.0.0.1:${_servidor.port}/modelo');

  Future<void> iniciar() async {
    _servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _servidor.listen((req) async {
      final resp = req.response;
      if (req.uri.path == '/modelo') {
        resp.statusCode = HttpStatus.found;
        resp.headers.set(
          HttpHeaders.locationHeader,
          '/cdn/arquivo?assinatura=x',
        );
        await resp.close();
        return;
      }
      final range = req.headers.value(HttpHeaders.rangeHeader);
      ranges.add(range);
      var inicio = 0;
      if (range != null) {
        inicio = int.parse(
          RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
        );
        resp.statusCode = HttpStatus.partialContent;
        resp.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $inicio-${dados.length - 1}/${dados.length}',
        );
      }
      final restante = dados.sublist(inicio);
      resp.contentLength = restante.length;
      if (restante.length <= bytesPorConexao) {
        resp.add(restante);
        await resp.close();
        return;
      }
      final socket = await resp.detachSocket();
      socket.add(restante.sublist(0, bytesPorConexao));
      await socket.flush();
      socket.destroy();
    });
  }

  Future<void> parar() => _servidor.close(force: true);
}

void main() {
  final dados = List<int>.generate(200000, (i) => i % 251);
  late Directory pasta;

  setUp(() async {
    pasta = await Directory.systemTemp.createTemp('modelo_ia_teste');
  });
  tearDown(() async {
    if (await pasta.exists()) await pasta.delete(recursive: true);
  });

  MotorIaNativo criarMotor(Uri url, {String hash = 'hash-ok'}) => MotorIaNativo(
    modelo: InfoModeloLocal.qwen35_2b,
    url: url,
    tamanhoBytes: dados.length,
    sha256: 'hash-ok',
    pastaBase: () async => pasta,
    calcularSha256: (_) async => hash,
    plataformaSuportada: true,
    esperaEntreTentativas: (_) => Duration.zero,
  );

  File arquivoModelo() =>
      File('${pasta.path}/modelos_ia/${InfoModeloLocal.qwen35_2b.arquivo}');

  test('retoma o download de onde parou apos queda de conexao', () async {
    final servidor = _ServidorInstavel(dados, bytesPorConexao: 70000);
    await servidor.iniciar();
    addTearDown(servidor.parar);

    final motor = criarMotor(servidor.url);
    await motor.baixarModelo();

    expect(motor.ultimoErro, isNull);
    expect(motor.estado.value, EstadoModeloLocal.pronto);
    expect(await arquivoModelo().readAsBytes(), dados);
    // 1a conexão sem Range; as seguintes continuam do byte recebido,
    // inclusive depois do redirecionamento para a "CDN".
    expect(servidor.ranges, [null, 'bytes=70000-', 'bytes=140000-']);
  });

  test('quedas seguidas mantem o parcial e mostram mensagem curta', () async {
    final servidor = _ServidorInstavel(dados, bytesPorConexao: 10000);
    await servidor.iniciar();
    addTearDown(servidor.parar);

    final motor = criarMotor(servidor.url);
    await motor.baixarModelo();

    expect(motor.estado.value, EstadoModeloLocal.naoBaixado);
    expect(motor.ultimoErro, contains('A conexão caiu'));
    expect(motor.ultimoErro, contains('30%'));
    expect(motor.ultimoErro, isNot(contains('http')));

    // Ao reabrir o app, o progresso parcial aparece para "Continuar download".
    final reaberto = criarMotor(servidor.url);
    await reaberto.inicializar();
    expect(reaberto.estado.value, EstadoModeloLocal.naoBaixado);
    expect(reaberto.progressoDownload.value, closeTo(0.3, 0.001));
  });

  test('arquivo com SHA-256 diferente e descartado', () async {
    final servidor = _ServidorInstavel(dados, bytesPorConexao: dados.length);
    await servidor.iniciar();
    addTearDown(servidor.parar);

    final motor = criarMotor(servidor.url, hash: 'outro-hash');
    await motor.baixarModelo();

    expect(motor.estado.value, EstadoModeloLocal.naoBaixado);
    expect(motor.ultimoErro, contains('corrompido'));
    expect(await arquivoModelo().exists(), isFalse);
    expect(await File('${arquivoModelo().path}.part').exists(), isFalse);
  });
}
