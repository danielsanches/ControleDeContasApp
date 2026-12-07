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

  /// Commit fixo do repositório no Hugging Face: `main` pode mudar de
  /// conteúdo, então o download aponta sempre para esta revisão.
  static const revisao = '9217f5db79a29953eb74d5343926648285ec7e67';
  static const url =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/$revisao/$arquivo';

  /// Tamanho e SHA-256 do arquivo nessa revisão (metadados LFS do Hugging Face).
  static const tamanhoBytes = 491400032;
  static const sha256 =
      '74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db';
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
