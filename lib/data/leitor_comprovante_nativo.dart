import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'leitor_comprovante.dart';

/// Leitor OCR 100% offline no Android usando Google ML Kit Text Recognition.
class LeitorComprovanteNativo implements LeitorComprovante {
  final ImagePicker _picker = ImagePicker();

  @override
  bool get suportado => Platform.isAndroid;

  @override
  Future<String?> lerTexto(OrigemImagemComprovante origem) async {
    if (!suportado) return null;
    final foto = await _picker.pickImage(
      source: origem == OrigemImagemComprovante.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 2048,
    );
    if (foto == null) return null;

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final input = InputImage.fromFilePath(foto.path);
      final resultado = await recognizer.processImage(input);
      final texto = resultado.text.trim();
      return texto.isEmpty ? null : texto;
    } finally {
      await recognizer.close();
    }
  }
}

LeitorComprovante criarLeitorComprovante() => LeitorComprovanteNativo();
