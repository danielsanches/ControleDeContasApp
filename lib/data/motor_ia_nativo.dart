import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'motor_ia_local.dart';

/// Motor de IA local no Android usando `llamadart` (llama.cpp + GGUF quantizado).
/// O modelo é baixado sob demanda pelo usuário e descarregado da RAM ao ficar ocioso.
class MotorIaNativo implements MotorIaLocal {
  @override
  final ValueNotifier<EstadoModeloLocal> estado = ValueNotifier(
    EstadoModeloLocal.naoBaixado,
  );

  @override
  final ValueNotifier<double> progressoDownload = ValueNotifier(0);

  String? _ultimoErro;
  @override
  String? get ultimoErro => _ultimoErro;

  LlamaEngine? _engine;
  Timer? _timerOciosidade;
  HttpClient? _clienteDownload;
  bool _cancelado = false;

  static const _ociosidadeMaxima = Duration(minutes: 2);

  Future<File> _arquivoModelo() async {
    final base = await getApplicationSupportDirectory();
    final pasta = Directory(p.join(base.path, 'modelos_ia'));
    if (!await pasta.exists()) {
      await pasta.create(recursive: true);
    }
    return File(p.join(pasta.path, InfoModeloLocal.arquivo));
  }

  @override
  Future<void> inicializar() async {
    if (!Platform.isAndroid) {
      estado.value = EstadoModeloLocal.indisponivel;
      return;
    }
    try {
      final arquivo = await _arquivoModelo();
      final existe = await arquivo.exists() && await arquivo.length() > 1000000;
      estado.value = existe
          ? (_engine != null
                ? EstadoModeloLocal.carregado
                : EstadoModeloLocal.pronto)
          : EstadoModeloLocal.naoBaixado;
    } catch (_) {
      estado.value = EstadoModeloLocal.naoBaixado;
    }
  }

  @override
  Future<void> baixarModelo() async {
    if (!Platform.isAndroid) return;
    if (estado.value == EstadoModeloLocal.baixando) return;

    _ultimoErro = null;
    _cancelado = false;
    progressoDownload.value = 0;
    estado.value = EstadoModeloLocal.baixando;

    final destino = await _arquivoModelo();
    final parcial = File('${destino.path}.part');
    IOSink? saida;

    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      _clienteDownload = client;

      final req = await client.getUrl(Uri.parse(InfoModeloLocal.url));
      req.followRedirects = true;
      req.maxRedirects = 8;
      final resp = await req.close();

      if (resp.statusCode != HttpStatus.ok) {
        throw HttpException('Falha no download (HTTP ${resp.statusCode}).');
      }

      final total = resp.contentLength;
      var recebidos = 0;
      saida = parcial.openWrite();

      await for (final bloco in resp) {
        if (_cancelado) {
          throw const _DownloadCancelado();
        }
        saida.add(bloco);
        recebidos += bloco.length;
        if (total > 0) {
          progressoDownload.value = (recebidos / total).clamp(0.0, 1.0);
        }
      }

      await saida.flush();
      await saida.close();
      saida = null;

      if (await destino.exists()) await destino.delete();
      await parcial.rename(destino.path);

      progressoDownload.value = 1.0;
      estado.value = EstadoModeloLocal.pronto;
    } on _DownloadCancelado {
      await _limparParcial(saida, parcial);
      progressoDownload.value = 0;
      estado.value = EstadoModeloLocal.naoBaixado;
    } catch (e) {
      await _limparParcial(saida, parcial);
      _ultimoErro = 'Não foi possível baixar o modelo: $e';
      progressoDownload.value = 0;
      estado.value = EstadoModeloLocal.naoBaixado;
    } finally {
      _clienteDownload?.close(force: true);
      _clienteDownload = null;
    }
  }

  Future<void> _limparParcial(IOSink? saida, File parcial) async {
    try {
      await saida?.close();
    } catch (_) {}
    try {
      if (await parcial.exists()) await parcial.delete();
    } catch (_) {}
  }

  @override
  void cancelarDownload() {
    _cancelado = true;
    _clienteDownload?.close(force: true);
  }

  @override
  Future<void> removerModelo() async {
    cancelarDownload();
    await liberarMemoria();
    try {
      final destino = await _arquivoModelo();
      if (await destino.exists()) await destino.delete();
      final parcial = File('${destino.path}.part');
      if (await parcial.exists()) await parcial.delete();
    } catch (_) {}
    progressoDownload.value = 0;
    estado.value = EstadoModeloLocal.naoBaixado;
  }

  @override
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
  }) async {
    if (!Platform.isAndroid) return null;
    if (estado.value != EstadoModeloLocal.pronto &&
        estado.value != EstadoModeloLocal.carregado) {
      return null;
    }

    _ultimoErro = null;
    try {
      if (_engine == null) {
        final arquivo = await _arquivoModelo();
        if (!await arquivo.exists()) {
          estado.value = EstadoModeloLocal.naoBaixado;
          return null;
        }
        _engine = await LlamaEngine.load(
          LlamaModel(ModelSource.path(arquivo.path)),
        );
        estado.value = EstadoModeloLocal.carregado;
      }

      _agendarDescarregamento();
      final sessao = ChatSession(_engine!, systemPrompt: sistema);
      final resposta = await sessao.send(
        prompt,
        params: GenerationParams(
          maxTokens: maxTokens,
          temp: 0.35,
          topP: 0.9,
        ),
      );
      _agendarDescarregamento();
      final texto = resposta.text.trim();
      return texto.isEmpty ? null : texto;
    } catch (e) {
      _ultimoErro = 'Erro na inferência local: $e';
      await liberarMemoria();
      return null;
    }
  }

  void _agendarDescarregamento() {
    _timerOciosidade?.cancel();
    _timerOciosidade = Timer(_ociosidadeMaxima, () {
      unawaited(liberarMemoria());
    });
  }

  @override
  Future<void> liberarMemoria() async {
    _timerOciosidade?.cancel();
    _timerOciosidade = null;
    final eng = _engine;
    _engine = null;
    if (eng != null) {
      try {
        await eng.dispose();
      } catch (_) {}
      if (estado.value == EstadoModeloLocal.carregado) {
        estado.value = EstadoModeloLocal.pronto;
      }
    }
  }
}

class _DownloadCancelado implements Exception {
  const _DownloadCancelado();
}

MotorIaLocal criarMotorIaLocal() => MotorIaNativo();
