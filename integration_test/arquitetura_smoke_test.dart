import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';

/// Gate G1 (Fase 0) — smoke test de arquitetura no aparelho.
///
/// Envie antes os arquivos fixados no plano:
///   adb push qwen2.5-0.5b-instruct-q4_k_m.gguf /data/local/tmp/
///   adb push Qwen3.5-2B-Q4_K_M.gguf /data/local/tmp/
///   adb push gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf /data/local/tmp/
///
/// Executar:
///   flutter test integration_test/arquitetura_smoke_test.dart -d `<device>`
const _pastaModelos = '/data/local/tmp';

const _modelos = {
  'Qwen2.5 0.5B (legado)': 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  'Qwen3.5 2B': 'Qwen3.5-2B-Q4_K_M.gguf',
  'Gemma 4 E2B QAT': 'gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf',
};

void main() {
  for (final entrada in _modelos.entries) {
    final caminho = '$_pastaModelos/${entrada.value}';
    test('carrega ${entrada.key} e gera texto', () async {
      if (!await File(caminho).exists()) {
        throw StateError('modelo ausente em $caminho — envie com adb push');
      }
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(caminho)),
      );
      try {
        final sessao = ChatSession(
          engine,
          systemPrompt: 'Responda com uma palavra.',
        );
        final resposta = await sessao.send(
          'Diga apenas: pronto',
          params: GenerationParams(maxTokens: 16, temp: 0),
          enableThinking: false,
        );
        final texto = resposta.text.trim();
        // ignore: avoid_print
        print('${entrada.key} -> "$texto"');
        expect(texto, isNotEmpty, reason: 'resposta vazia do modelo');
      } finally {
        await engine.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
