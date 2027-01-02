import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'capacidade_dispositivo.dart';
import 'motor_ia_local.dart';

/// Motor de IA local no Android usando `llamadart` (llama.cpp + GGUF quantizado).
/// O modelo do tier escolhido é baixado sob demanda pelo usuário e descarregado
/// da RAM ao ficar ocioso.
class MotorIaNativo implements MotorIaLocal {
  /// Os parâmetros opcionais existem para testes (servidor local, pasta
  /// temporária, hash falso, sonda de memória); o app usa os valores padrão.
  MotorIaNativo({
    this._modelo,
    this._url,
    this._tamanhoBytes,
    this._sha256,
    Future<Directory> Function()? pastaBase,
    Future<String?> Function(File arquivo)? calcularSha256,
    bool? plataformaSuportada,
    Duration Function(int tentativa)? esperaEntreTentativas,
    Future<CapacidadeDispositivo> Function()? memoriaDisponivel,
  }) : _pastaBase = pastaBase ?? getApplicationSupportDirectory,
       _calcularSha256 = calcularSha256 ?? _sha256PeloAndroid,
       _suportado = plataformaSuportada ?? Platform.isAndroid,
       _espera = esperaEntreTentativas ?? ((n) => Duration(seconds: 3 * n)),
       _memoriaDisponivel = memoriaDisponivel ?? _capacidadeMemoria;

  /// Nome do modelo único das versões anteriores, removido uma vez no start.
  static const _arquivoLegado = 'qwen2.5-0.5b-instruct-q4_k_m.gguf';

  InfoModeloLocal? _modelo;
  final Uri? _url;
  final int? _tamanhoBytes;
  final String? _sha256;
  final Future<Directory> Function() _pastaBase;
  final Future<String?> Function(File arquivo) _calcularSha256;
  final bool _suportado;
  final Duration Function(int tentativa) _espera;
  final Future<CapacidadeDispositivo> Function() _memoriaDisponivel;

  Uri _urlDe(InfoModeloLocal modelo) => _url ?? Uri.parse(modelo.url);
  int _tamanhoDe(InfoModeloLocal modelo) =>
      _tamanhoBytes ?? modelo.tamanhoBytes;
  String _shaDe(InfoModeloLocal modelo) => _sha256 ?? modelo.sha256;

  static Future<CapacidadeDispositivo> _capacidadeMemoria() =>
      DetectorCapacidade().detectar();

  /// Quedas de conexão são comuns em ~490 MB pelo celular: o download tenta de
  /// novo sozinho, continuando do byte em que parou (HTTP Range).
  static const _tentativasMax = 6;

  /// Sem receber nada por esse tempo, a conexão é tratada como caída.
  static const _semDadosMax = Duration(seconds: 45);

  @override
  final ValueNotifier<EstadoModeloLocal> estado = ValueNotifier(
    EstadoModeloLocal.naoBaixado,
  );

  @override
  final ValueNotifier<double> progressoDownload = ValueNotifier(0);

  String? _ultimoErro;
  @override
  String? get ultimoErro => _ultimoErro;

  bool _removeuLegado = false;
  @override
  bool get removeuLegado => _removeuLegado;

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

  static Future<String?> _sha256PeloAndroid(File arquivo) =>
      _canal.invokeMethod<String>('sha256Arquivo', {'caminho': arquivo.path});

  Future<Directory> _pastaModelos() async {
    final base = await _pastaBase();
    final pasta = Directory(p.join(base.path, 'modelos_ia'));
    if (!await pasta.exists()) {
      await pasta.create(recursive: true);
    }
    return pasta;
  }

  Future<File> _arquivoModelo(InfoModeloLocal modelo) async {
    final pasta = await _pastaModelos();
    return File(p.join(pasta.path, modelo.arquivo));
  }

  @override
  void configurarModelo(InfoModeloLocal modelo) {
    _modelo = modelo;
  }

  /// Remove uma vez o arquivo do modelo antigo (e eventual parcial), sem tocar
  /// no modelo/parcial atual. Roda antes do gate de suporte e de capacidade.
  Future<void> _limparLegado() async {
    if (_modelo?.arquivo == _arquivoLegado) return;
    try {
      final pasta = await _pastaModelos();
      final legado = File(p.join(pasta.path, _arquivoLegado));
      final parcial = File('${legado.path}.part');
      final existia = await legado.exists() || await parcial.exists();
      await _apagar(legado);
      await _apagar(parcial);
      if (existia) _removeuLegado = true;
    } catch (_) {}
  }

  @override
  Future<void> inicializar() async {
    await _limparLegado();
    if (!_suportado) {
      estado.value = EstadoModeloLocal.indisponivel;
      return;
    }
    final modelo = _modelo;
    if (modelo == null) {
      estado.value = EstadoModeloLocal.naoBaixado;
      return;
    }
    try {
      final arquivo = await _arquivoModelo(modelo);
      final tamanho = _tamanhoDe(modelo);
      final existe =
          await arquivo.exists() && await arquivo.length() == tamanho;
      estado.value = existe
          ? (_engine != null
                ? EstadoModeloLocal.carregado
                : EstadoModeloLocal.pronto)
          : EstadoModeloLocal.naoBaixado;
      if (!existe) {
        // Download interrompido antes: mostra quanto já foi baixado, para
        // o botão "Continuar download" retomar dali.
        final parcial = File('${arquivo.path}.part');
        if (await parcial.exists()) {
          final feito = await parcial.length();
          progressoDownload.value = (feito / tamanho).clamp(0.0, 1.0);
        }
      }
    } catch (_) {
      estado.value = EstadoModeloLocal.naoBaixado;
    }
  }

  @override
  Future<void> baixarModelo() async {
    final modelo = _modelo;
    if (!_suportado || modelo == null) return;
    if (estado.value == EstadoModeloLocal.baixando) return;

    _ultimoErro = null;
    _cancelado = false;
    estado.value = EstadoModeloLocal.baixando;

    final tamanho = _tamanhoDe(modelo);
    final url = _urlDe(modelo);
    final sha256 = _shaDe(modelo);
    final destino = await _arquivoModelo(modelo);
    final parcial = File('${destino.path}.part');

    try {
      for (var tentativa = 1; ; tentativa++) {
        try {
          await _baixarRestante(parcial, url, tamanho);
          break;
        } on _DownloadCancelado {
          rethrow;
        } catch (e) {
          if (_cancelado) throw const _DownloadCancelado();
          if (tentativa >= _tentativasMax || !_falhaTemporaria(e)) rethrow;
          debugPrint(
            'Download do modelo: tentativa $tentativa falhou (${_resumo(e)})',
          );
          await Future<void>.delayed(_espera(tentativa));
          if (_cancelado) throw const _DownloadCancelado();
        }
      }

      if (await parcial.length() != tamanho) {
        await _apagar(parcial);
        throw const _ArquivoInvalido();
      }
      final hash = await _calcularSha256(parcial);
      if (_cancelado) throw const _DownloadCancelado();
      if (hash?.toLowerCase() != sha256.toLowerCase()) {
        // Arquivo corrompido: retomar não adianta, recomeça do zero.
        await _apagar(parcial);
        throw const _ArquivoInvalido();
      }

      if (await destino.exists()) await destino.delete();
      await parcial.rename(destino.path);

      progressoDownload.value = 1.0;
      estado.value = EstadoModeloLocal.pronto;
    } on _DownloadCancelado {
      await _apagar(parcial);
      progressoDownload.value = 0;
      estado.value = EstadoModeloLocal.naoBaixado;
    } catch (e) {
      debugPrint('Download do modelo falhou: ${_resumo(e)}');
      // Mantém o .part: "Continuar download" retoma de onde parou.
      _ultimoErro = _mensagemDeErro(e);
      estado.value = EstadoModeloLocal.naoBaixado;
    }
  }

  /// Baixa o que falta do arquivo, continuando de [parcial] quando já existe.
  /// Segue os redirecionamentos manualmente para reenviar o cabeçalho Range
  /// (o Hugging Face redireciona para uma CDN com URL assinada temporária).
  Future<void> _baixarRestante(
    File parcial,
    Uri urlInicial,
    int tamanho,
  ) async {
    final inicio = await parcial.exists() ? await parcial.length() : 0;
    if (inicio >= tamanho) return;
    progressoDownload.value = inicio / tamanho;

    final cliente = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    _clienteDownload = cliente;
    IOSink? saida;
    try {
      var url = urlInicial;
      late HttpClientResponse resp;
      for (var saltos = 0; ; saltos++) {
        final req = await cliente.getUrl(url);
        req.followRedirects = false;
        if (inicio > 0) {
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=$inicio-');
        }
        resp = await req.close();
        final proximo = resp.headers.value(HttpHeaders.locationHeader);
        if (!resp.isRedirect || proximo == null) break;
        await resp.drain<void>();
        if (saltos >= 8) throw const _FalhaHttp(310);
        url = url.resolve(proximo);
      }

      var recebidos = inicio;
      if (resp.statusCode == HttpStatus.partialContent && inicio > 0) {
        saida = parcial.openWrite(mode: FileMode.append);
      } else if (resp.statusCode == HttpStatus.ok) {
        // Servidor ignorou o Range: recomeça o arquivo.
        recebidos = 0;
        saida = parcial.openWrite();
      } else {
        await resp.drain<void>().catchError((_) {});
        throw _FalhaHttp(resp.statusCode);
      }

      await for (final bloco in resp.timeout(_semDadosMax)) {
        if (_cancelado) throw const _DownloadCancelado();
        saida.add(bloco);
        recebidos += bloco.length;
        progressoDownload.value = (recebidos / tamanho).clamp(0.0, 1.0);
      }
      await saida.flush();
    } finally {
      try {
        await saida?.close();
      } catch (_) {}
      cliente.close(force: true);
      if (identical(_clienteDownload, cliente)) _clienteDownload = null;
    }
  }

  /// Erro sem a URL assinada da CDN (não vai para o log).
  static String _resumo(Object e) =>
      e is HttpException ? 'HttpException: ${e.message}' : '$e';

  static bool _falhaTemporaria(Object e) =>
      e is SocketException ||
      e is HttpException ||
      e is TimeoutException ||
      e is TlsException ||
      (e is _FalhaHttp &&
          (e.status >= 500 || e.status == 429 || e.status == 408));

  String _mensagemDeErro(Object e) {
    if (e is _ArquivoInvalido) {
      return 'O arquivo baixado veio corrompido e foi descartado. '
          'Toque em "Baixar modelo offline" para tentar de novo.';
    }
    if (e is _FalhaHttp) {
      return 'O servidor do modelo recusou o download (HTTP ${e.status}). '
          'Tente novamente mais tarde.';
    }
    final feito = (progressoDownload.value * 100).toStringAsFixed(0);
    return 'A conexão caiu durante o download ($feito% baixado). '
        'Confira a internet e toque em "Continuar download" para retomar '
        'de onde parou.';
  }

  Future<void> _apagar(File arquivo) async {
    try {
      if (await arquivo.exists()) await arquivo.delete();
    } catch (_) {}
  }

  @override
  void cancelarDownload() {
    if (estado.value != EstadoModeloLocal.baixando) return;
    _cancelado = true;
    _clienteDownload?.close(force: true);
  }

  @override
  Future<void> removerModelo() async {
    cancelarDownload();
    await liberarMemoria();
    final modelo = _modelo;
    if (modelo != null) {
      try {
        final destino = await _arquivoModelo(modelo);
        if (await destino.exists()) await destino.delete();
        final parcial = File('${destino.path}.part');
        if (await parcial.exists()) await parcial.delete();
      } catch (_) {}
    }
    progressoDownload.value = 0;
    estado.value = EstadoModeloLocal.naoBaixado;
  }

  @override
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
    double? temperatura,
  }) async {
    if (!_suportado || _modelo == null) return null;
    if (estado.value != EstadoModeloLocal.pronto &&
        estado.value != EstadoModeloLocal.carregado) {
      return null;
    }

    return _exclusivo(() => _gerar(sistema, prompt, maxTokens, temperatura));
  }

  Future<String?> _gerar(
    String sistema,
    String prompt,
    int maxTokens,
    double? temperatura,
  ) async {
    final modelo = _modelo;
    if (modelo == null) return null;
    if (estado.value != EstadoModeloLocal.pronto &&
        estado.value != EstadoModeloLocal.carregado) {
      return null;
    }
    _ultimoErro = null;
    try {
      if (_engine == null) {
        final arquivo = await _arquivoModelo(modelo);
        if (!await arquivo.exists()) {
          estado.value = EstadoModeloLocal.naoBaixado;
          return null;
        }
        // G3: reconsulta a memória disponível no momento do carregamento.
        final capacidade = await _memoriaDisponivel();
        if (!memoriaSuficienteParaModelo(modelo, capacidade)) {
          return null;
        }
        _engine = await LlamaEngine.load(
          LlamaModel(ModelSource.path(arquivo.path)),
          params: ModelParams(contextSize: modelo.contextoMaximo),
        );
        estado.value = EstadoModeloLocal.carregado;
      }

      _agendarDescarregamento();
      final sessao = ChatSession(
        _engine!,
        systemPrompt: sistema,
        maxContextTokens: modelo.contextoMaximo,
      );
      final resposta = await sessao.send(
        prompt,
        params: GenerationParams(
          maxTokens: maxTokens,
          temp: temperatura ?? modelo.temperatura,
          topP: modelo.topP,
          topK: modelo.topK,
        ),
        enableThinking: false,
      );
      _agendarDescarregamento();
      // G2 (defesa em profundidade): thinking separado ou tag no texto
      // descartam a resposta e caem no fallback determinístico.
      if (resposta.thinking.trim().isNotEmpty) return null;
      return removerBlocoRaciocinio(resposta.text);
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

class _FalhaHttp implements Exception {
  const _FalhaHttp(this.status);
  final int status;

  @override
  String toString() => 'HTTP $status';
}

class _ArquivoInvalido implements Exception {
  const _ArquivoInvalido();

  @override
  String toString() => 'tamanho ou SHA-256 do modelo não confere';
}

MotorIaLocal criarMotorIaLocal() => MotorIaNativo();
