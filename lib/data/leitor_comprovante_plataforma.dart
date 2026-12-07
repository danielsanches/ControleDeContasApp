// OCR nativo via ML Kit só existe em plataformas com dart:io (Android).
export 'leitor_comprovante_web.dart'
    if (dart.library.io) 'leitor_comprovante_nativo.dart';
