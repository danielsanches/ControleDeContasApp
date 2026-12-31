import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'leitor_comprovante.dart';
import 'temporarios.dart';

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
    try {
      return await _processarCaminho(foto.path);
    } finally {
      await removerArquivoSeExistir(foto.path);
    }
  }

  @override
  Future<String?> recuperarTextoPendente() async {
    if (!suportado) return null;
    String? caminho;
    try {
      final lost = await _picker.retrieveLostData();
      final arquivo = lost.file;
      if (lost.isEmpty || arquivo == null) return null;
      caminho = arquivo.path;
      return await _processarCaminho(caminho);
    } catch (_) {
      return null;
    } finally {
      if (caminho != null) await removerArquivoSeExistir(caminho);
    }
  }
}

LeitorComprovante criarLeitorComprovante() => LeitorComprovanteNativo();
