import 'leitor_comprovante.dart';

/// Stub na Web (OCR via ML Kit nativo só existe no Android/iOS).
class LeitorComprovanteNativo implements LeitorComprovante {
  @override
  bool get suportado => false;

  @override
  Future<String?> lerTexto(OrigemImagemComprovante origem) async => null;

  @override
  Future<String?> recuperarTextoPendente() async => null;
}

LeitorComprovante criarLeitorComprovante() => LeitorComprovanteNativo();
