import 'package:flutter/foundation.dart';

import 'capacidade_dispositivo.dart';

enum EstadoModeloLocal { naoBaixado, baixando, pronto, carregado, indisponivel }

/// Descritor de um modelo local (GGUF) do catálogo por tier e seus limiares.
class InfoModeloLocal {
  const InfoModeloLocal({
    required this.id,
    required this.nome,
    required this.tamanhoRotulo,
    required this.arquivo,
    required this.revisao,
    required this.url,
    required this.tamanhoBytes,
    required this.sha256,
    required this.ramMinimaBytes,
    required this.availRamMinimoBytes,
    required this.armazenamentoMinimoBytes,
    required this.contextoMaximo,
    required this.temperatura,
    required this.topP,
    required this.topK,
    required this.licenca,
    required this.urlLicenca,
  });

  final String id;
  final String nome;
  final String tamanhoRotulo;
  final String arquivo;

  /// Commit fixo do repositório no Hugging Face: `main` pode mudar de
  /// conteúdo, então o download aponta sempre para esta revisão.
  final String revisao;
  final String url;

  /// Tamanho e SHA-256 do arquivo nessa revisão (metadados LFS do Hugging Face).
  final int tamanhoBytes;
  final String sha256;

  /// RAM total mínima do aparelho para este tier (piso de 6 GB = 5,2e9 bytes;
  /// classe 8 GB = 7e9 bytes).
  final int ramMinimaBytes;

  /// RAM disponível mínima no momento de carregar o modelo (G3).
  final int availRamMinimoBytes;

  /// Espaço livre mínimo antes do download (arquivo + `.part` + margem).
  final int armazenamentoMinimoBytes;

  /// Contexto fixado explicitamente no motor e na sessão de chat (tokens).
  final int contextoMaximo;

  /// Parâmetros de geração recomendados para o modelo.
  final double temperatura;
  final double topP;
  final int topK;

  /// Licença dos pesos e link do texto (aviso exibido no painel do modelo).
  final String licenca;
  final String urlLicenca;

  static const qwen352b = InfoModeloLocal(
    id: 'qwen3.5-2b',
    nome: 'Qwen3.5 2B',
    tamanhoRotulo: '~1,28 GB',
    arquivo: 'Qwen3.5-2B-Q4_K_M.gguf',
    revisao: 'f6d5376be1edb4d416d56da11e5397a961aca8ae',
    url:
        'https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/'
        'f6d5376be1edb4d416d56da11e5397a961aca8ae/Qwen3.5-2B-Q4_K_M.gguf',
    tamanhoBytes: 1280835840,
    sha256: 'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223',
    ramMinimaBytes: 5200000000,
    availRamMinimoBytes: 2000000000,
    armazenamentoMinimoBytes: 3000000000,
    contextoMaximo: 4096,
    temperatura: 0.7,
    topP: 0.8,
    topK: 20,
    licenca: 'Apache 2.0',
    urlLicenca:
        'https://huggingface.co/Qwen/Qwen3.5-2B/blob/'
        '15852e8c16360a2fea060d615a32b45270f8a8fc/LICENSE',
  );

  static const gemma4e2b = InfoModeloLocal(
    id: 'gemma4-e2b',
    nome: 'Gemma 4 E2B',
    tamanhoRotulo: '~2,62 GB',
    arquivo: 'gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf',
    revisao: '66a399f68ddd113b06dff02fca9523e55465d11d',
    url:
        'https://huggingface.co/unsloth/gemma-4-E2B-it-qat-GGUF/resolve/'
        '66a399f68ddd113b06dff02fca9523e55465d11d/'
        'gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf',
    tamanhoBytes: 2620370976,
    sha256: 'e531007218dfab990486a5de7676a6932d6ea8dea233d1f698d7c21cf8a16889',
    ramMinimaBytes: 7000000000,
    availRamMinimoBytes: 3500000000,
    armazenamentoMinimoBytes: 5000000000,
    contextoMaximo: 4096,
    temperatura: 1.0,
    topP: 0.95,
    topK: 64,
    licenca: 'Apache 2.0',
    urlLicenca: 'https://ai.google.dev/gemma/docs/gemma_4_license',
  );

  /// Tiers disponíveis, do menor para o maior.
  static const catalogo = [qwen352b, gemma4e2b];

  /// Escolhe o maior tier que o aparelho suporta; null se nenhum.
  static InfoModeloLocal? paraDispositivo(CapacidadeDispositivo capacidade) {
    if (!capacidade.android ||
        !capacidade.is64Bit ||
        capacidade.isLowRamDevice) {
      return null;
    }
    InfoModeloLocal? escolhido;
    for (final modelo in catalogo) {
      if (capacidade.totalRamBytes < modelo.ramMinimaBytes) continue;
      if (escolhido == null ||
          modelo.ramMinimaBytes > escolhido.ramMinimaBytes) {
        escolhido = modelo;
      }
    }
    return escolhido;
  }

  /// Texto de status de hardware exibido em Mais > Assistente.
  static String resumoStatus(CapacidadeDispositivo capacidade) {
    if (!capacidade.android) {
      return 'Disponível apenas no Android (modo leve ativo na web).';
    }
    if (capacidade.totalRamBytes <= 0) {
      return 'Não foi possível verificar a memória deste aparelho.';
    }
    if (!capacidade.is64Bit) {
      return 'Desabilitado automaticamente (requer Android 64-bit).';
    }
    final modelo = paraDispositivo(capacidade);
    if (modelo == null) {
      if (capacidade.isLowRamDevice) {
        return 'Desabilitado automaticamente (aparelho marcado como low-RAM).';
      }
      final ram = (capacidade.totalRamBytes / (1024 * 1024 * 1024))
          .toStringAsFixed(1)
          .replaceAll('.', ',');
      return 'Desabilitado automaticamente ($ram GB de RAM — mínimo 6 GB).';
    }
    final ram = (capacidade.totalRamBytes / (1024 * 1024 * 1024))
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return '$ram GB de RAM detectados — elegível para ${modelo.nome} '
        '(${modelo.tamanhoRotulo}).';
  }
}

/// Remove o bloco de raciocínio delimitado no início da resposta (`...`
/// ou `<|channel>thought ... <channel|>`). Retorna null se o bloco ficou
/// aberto ou se ainda restou tag de raciocínio delimitado no texto; nunca
/// descarta pontuação comum como "...".
String? removerBlocoRaciocinio(String resposta) {
  var texto = resposta.trimLeft();
  const abreThink = '\u003cthink\u003e';
  const fechaThink = '\u003c/think\u003e';
  const abreCanal = '\u003c|channel\u003ethought';
  const fechaCanal = '\u003cchannel|\u003e';
  if (texto.startsWith(abreThink)) {
    final fim = texto.indexOf(fechaThink);
    if (fim < 0) return null;
    texto = texto.substring(fim + fechaThink.length).trimLeft();
  }
  if (texto.startsWith(abreCanal)) {
    final fim = texto.indexOf(fechaCanal);
    if (fim < 0) return null;
    texto = texto.substring(fim + fechaCanal.length).trimLeft();
  }
  for (final marcador in [abreThink, fechaThink, abreCanal, fechaCanal]) {
    if (texto.contains(marcador)) return null;
  }
  texto = texto.trim();
  return texto.isEmpty ? null : texto;
}

/// Gate G3: se a RAM disponível no momento do carregamento cobre o piso do
/// modelo. Heurística com viés para liberar (availMem inclui cache).
bool memoriaSuficienteParaModelo(
  InfoModeloLocal modelo,
  CapacidadeDispositivo capacidade,
) => capacidade.availRamBytes >= modelo.availRamMinimoBytes;

/// Interface do motor de IA local (implementação real no Android e stub na Web).
abstract class MotorIaLocal {
  ValueListenable<EstadoModeloLocal> get estado;
  ValueListenable<double> get progressoDownload;
  String? get ultimoErro;

  /// True quando um arquivo do modelo legado (Qwen2.5 0.5B) foi removido na
  /// inicialização; usado pela UI para explicar a troca de modelo uma vez.
  bool get removeuLegado;

  /// Define o modelo (descritor do catálogo) que o motor baixa e executa.
  void configurarModelo(InfoModeloLocal modelo);

  Future<void> inicializar();
  Future<void> baixarModelo();
  void cancelarDownload();
  Future<void> removerModelo();

  /// Executa inferência 100% offline. Retorna null se indisponível ou em erro.
  /// [temperatura] sobrescreve a temperatura recomendada do modelo quando
  /// informada (ex.: consultas SQL com temperatura baixa).
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
    double? temperatura,
  });

  /// Descarrega o modelo da RAM (chamado em ociosidade, background ou pressão de memória).
  Future<void> liberarMemoria();
}
