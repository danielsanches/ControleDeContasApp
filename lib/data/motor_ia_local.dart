import 'package:flutter/foundation.dart';

enum EstadoModeloLocal {
  naoBaixado,
  baixando,
  pronto,
  carregado,
  indisponivel,
}

/// Metadados do modelo compacto aberto (Apache 2.0, sem token) usado no Android.
class InfoModeloLocal {
  static const nome = 'Qwen 2.5 0.5B (Compacto)';
  static const tamanhoRotulo = '~490 MB';
  static const arquivo = 'qwen2.5-0.5b-instruct-q4_k_m.gguf';
  static const url =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/$arquivo';
}

/// Interface do motor de IA local (implementação real no Android e stub na Web).
abstract class MotorIaLocal {
  ValueListenable<EstadoModeloLocal> get estado;
  ValueListenable<double> get progressoDownload;
  String? get ultimoErro;

  Future<void> inicializar();
  Future<void> baixarModelo();
  void cancelarDownload();
  Future<void> removerModelo();

  /// Executa inferência 100% offline. Retorna null se indisponível ou em erro.
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
  });

  /// Descarrega o modelo da RAM (chamado em ociosidade, background ou pressão de memória).
  Future<void> liberarMemoria();
}
