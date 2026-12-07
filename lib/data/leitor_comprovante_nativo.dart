import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'leitor_comprovante.dart';

/// Leitor OCR 100% offline no Android usando Google ML Kit Text Recognition.
class LeitorComprovanteNativo implements LeitorComprovante {
  final ImagePicker _picker = ImagePicker();

  @override
  bool get suportado => Platform.isAndroid;

  Future<String?> _processarCaminho(String caminho) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final input = InputImage.fromFilePath(caminho);
      final resultado = await recognizer.processImage(input);
      final texto = resultado.text.trim();
      return texto.isEmpty ? null : texto;
    } finally {
      await recognizer.close();
    }
  }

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
    return _processarCaminho(foto.path);
  }

  @override
  Future<String?> recuperarTextoPendente() async {
    if (!suportado) return null;
    try {
      final lost = await _picker.retrieveLostData();
      if (lost.isEmpty || lost.file == null) return null;
      return await _processarCaminho(lost.file!.path);
    } catch (_) {
      return null;
    }
  }
}

LeitorComprovante criarLeitorComprovante() => LeitorComprovanteNativo();
