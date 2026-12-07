import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum MotivoFalhaVoz {
  semPermissao,
  semReconhecimentoLocal,
  semPacotePtBr,
  naoEntendeu,
  ocupado,
  outro,
}

/// Falha ao ouvir, com mensagem pronta para o usuário.
class FalhaVoz implements Exception {
  const FalhaVoz(this.motivo);
  final MotivoFalhaVoz motivo;

  String get mensagem => switch (motivo) {
    MotivoFalhaVoz.semPermissao =>
      'Permita o uso do microfone para lançar por voz.',
    MotivoFalhaVoz.semReconhecimentoLocal =>
      'Este aparelho não tem reconhecimento de voz offline (exige Android 12 '
          'ou mais novo com o app Google). Por privacidade, o app não envia '
          'sua voz para a internet.',
    MotivoFalhaVoz.semPacotePtBr =>
      'Falta o pacote de voz offline em português (Brasil) neste aparelho.',
    MotivoFalhaVoz.naoEntendeu =>
      'Não entendi. Fale de novo, por exemplo: "mercado 85 reais ontem".',
    MotivoFalhaVoz.ocupado => 'O microfone já está em uso. Tente de novo.',
    MotivoFalhaVoz.outro => 'Não foi possível usar o microfone agora.',
  };

  @override
  String toString() => 'FalhaVoz($motivo)';
}

/// Reconhecimento de fala para lançar contas por voz (pt-BR, só no aparelho).
abstract class ReconhecedorVoz {
  bool get suportado;

  /// Ouve uma frase. [aoParcial] recebe o texto enquanto a pessoa fala.
  /// Devolve o texto final, ou null se nada foi dito ou a escuta foi
  /// cancelada. Lança [FalhaVoz].
  Future<String?> ouvir({required ValueChanged<String> aoParcial});

  /// Encerra a escuta e usa o que já foi reconhecido.
  Future<void> concluir();

  /// Encerra a escuta descartando o que foi ouvido.
  Future<void> cancelar();

  /// Pede ao Android o pacote de voz pt-BR offline (Android 13+). Devolve
  /// false se o aparelho não oferece esse download.
  Future<bool> baixarPacotePtBr();
}

/// Usa o reconhecedor do Android somente no aparelho: antes de ouvir confere
/// se existe reconhecimento local, porque o plugin cairia em silêncio no
/// reconhecedor comum (que pode usar a internet) quando ele não existe.
class ReconhecedorVozAndroid implements ReconhecedorVoz {
  ReconhecedorVozAndroid({SpeechToText? stt, MethodChannel? canal})
    : _stt = stt ?? SpeechToText(),
      _canal = canal ?? const MethodChannel(_nomeCanal);

  static const _nomeCanal = 'br.com.contas.contas_simples/dispositivo';

  final SpeechToText _stt;
  final MethodChannel _canal;
  bool _iniciado = false;
  Completer<String?>? _pedido;
  String _ultimo = '';

  @override
  bool get suportado =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> ouvir({required ValueChanged<String> aoParcial}) async {
    if (!suportado) throw const FalhaVoz(MotivoFalhaVoz.outro);
    if (_pedido != null) throw const FalhaVoz(MotivoFalhaVoz.ocupado);

    if (!await _temReconhecimentoLocal()) {
      throw const FalhaVoz(MotivoFalhaVoz.semReconhecimentoLocal);
    }
    if (!_iniciado) {
      _iniciado = await _stt.initialize(onError: _aoErro, onStatus: _aoStatus);
      if (!_iniciado) {
        throw FalhaVoz(
          await _stt.hasPermission
              ? MotivoFalhaVoz.outro
              : MotivoFalhaVoz.semPermissao,
        );
      }
    }

    final pedido = Completer<String?>();
    _pedido = pedido;
    _ultimo = '';
    try {
      await _stt.listen(
        onResult: (r) {
          if (!identical(_pedido, pedido)) return;
          _ultimo = r.recognizedWords;
          aoParcial(_ultimo);
          if (r.finalResult) _encerrar(_ultimo);
        },
        listenOptions: SpeechListenOptions(
          onDevice: true,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          localeId: 'pt_BR',
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (_) {
      _pedido = null;
      throw const FalhaVoz(MotivoFalhaVoz.outro);
    }
    // Rede de segurança: se o Android não iniciar a escuta nem avisar o fim,
    // a tela não fica presa esperando.
    return pedido.future.timeout(
      const Duration(seconds: 40),
      onTimeout: () {
        final texto = _ultimo.trim();
        unawaited(cancelar());
        return texto.isEmpty ? null : texto;
      },
    );
  }

  Future<bool> _temReconhecimentoLocal() async {
    try {
      return await _canal.invokeMethod<bool>('vozNoAparelho') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void _encerrar(String texto) {
    final pedido = _pedido;
    if (pedido == null || pedido.isCompleted) return;
    _pedido = null;
    final limpo = texto.trim();
    pedido.complete(limpo.isEmpty ? null : limpo);
  }

  void _falhar(MotivoFalhaVoz motivo) {
    final pedido = _pedido;
    if (pedido == null || pedido.isCompleted) return;
    _pedido = null;
    pedido.completeError(FalhaVoz(motivo));
  }

  void _aoStatus(String status) {
    // "done" chega depois do resultado final; se não houve resultado final,
    // usa o último parcial.
    if (status == SpeechToText.doneStatus) _encerrar(_ultimo);
  }

  void _aoErro(SpeechRecognitionError erro) {
    // Silêncio ou fala não reconhecida depois de já ter texto: usa o texto.
    if (_ultimo.trim().isNotEmpty &&
        (erro.errorMsg == 'error_no_match' ||
            erro.errorMsg == 'error_speech_timeout')) {
      _encerrar(_ultimo);
      return;
    }
    _falhar(motivoDoErro(erro.errorMsg));
  }

  /// Traduz o código de erro do Android para o motivo mostrado ao usuário.
  @visibleForTesting
  static MotivoFalhaVoz motivoDoErro(String codigo) => switch (codigo) {
    'error_permission' => MotivoFalhaVoz.semPermissao,
    'error_language_not_supported' ||
    'error_language_unavailable' => MotivoFalhaVoz.semPacotePtBr,
    'error_no_match' || 'error_speech_timeout' => MotivoFalhaVoz.naoEntendeu,
    'error_busy' => MotivoFalhaVoz.ocupado,
    _ => MotivoFalhaVoz.outro,
  };

  @override
  Future<void> concluir() async {
    if (_stt.isListening) await _stt.stop();
  }

  @override
  Future<void> cancelar() async {
    final pedido = _pedido;
    _pedido = null;
    if (pedido != null && !pedido.isCompleted) pedido.complete(null);
    if (_stt.isListening) await _stt.cancel();
  }

  @override
  Future<bool> baixarPacotePtBr() async {
    try {
      return await _canal.invokeMethod<bool>('baixarPacoteVozPtBr') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

ReconhecedorVoz criarReconhecedorVoz() => ReconhecedorVozAndroid();
