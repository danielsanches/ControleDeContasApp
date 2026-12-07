enum OrigemImagemComprovante { camera, galeria }

/// Abstração para capturar imagem e extrair texto via OCR offline (Android).
abstract class LeitorComprovante {
  bool get suportado;

  /// Abre câmera ou galeria, executa OCR offline e devolve o texto reconhecido
  /// (ou null se o usuário cancelar).
  Future<String?> lerTexto(OrigemImagemComprovante origem);
}
