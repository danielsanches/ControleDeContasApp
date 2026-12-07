import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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

  /// Fila de uso exclusivo do motor: inferência, carga e descarga rodam uma
  /// por vez. Evita carregar o modelo duas vezes (RAM em dobro) e descartar
  /// o motor nativo no meio de uma geração.
  Future<void> _fila = Future.value();

  static const _canal = MethodChannel(
    'br.com.contas.contas_simples/dispositivo',
  );

  Future<T> _exclusivo<T>(Future<T> Function() acao) {
    final anterior = _fila;
    final vez = Completer<void>();
    _fila = vez.future;
    return anterior.then((_) => acao()).whenComplete(vez.complete);
  }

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
      final existe =
          await arquivo.exists() &&
          await arquivo.length() == InfoModeloLocal.tamanhoBytes;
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

      if (recebidos != InfoModeloLocal.tamanhoBytes) {
        throw HttpException(
          'Download incompleto ($recebidos de ${InfoModeloLocal.tamanhoBytes} bytes).',
        );
      }
      final hash = await _canal.invokeMethod<String>('sha256Arquivo', {
        'caminho': parcial.path,
      });
      if (_cancelado) throw const _DownloadCancelado();
      if (hash?.toLowerCase() != InfoModeloLocal.sha256) {
        throw const FormatException(
          'Arquivo baixado não confere com o modelo esperado (SHA-256).',
        );
      }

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
      // Cancelar fecha a conexão à força, o que chega aqui como erro de rede.
      _ultimoErro = _cancelado ? null : 'Não foi possível baixar o modelo: $e';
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

    return _exclusivo(() => _gerar(sistema, prompt, maxTokens));
  }

  Future<String?> _gerar(String sistema, String prompt, int maxTokens) async {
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
      await _descarregar();
      return null;
    }
  }

  void _agendarDescarregamento() {
    _timerOciosidade?.cancel();
    _timerOciosidade = Timer(_ociosidadeMaxima, () {
      unawaited(liberarMemoria());
    });
  }

  /// Entra na fila: se houver inferência em andamento, o modelo só é
  /// descarregado quando ela terminar.
  @override
  Future<void> liberarMemoria() {
    _timerOciosidade?.cancel();
    _timerOciosidade = null;
    return _exclusivo(_descarregar);
  }

  Future<void> _descarregar() async {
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
