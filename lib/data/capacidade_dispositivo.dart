import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Capacidade de memória e hardware do aparelho para decidir se um modelo
/// de IA local (SLM) pode ser habilitado sem risco de travamentos (LMK).
class CapacidadeDispositivo {
  const CapacidadeDispositivo({
    required this.totalRamBytes,
    required this.availRamBytes,
    required this.freeStorageBytes,
    required this.isLowRamDevice,
    required this.is64Bit,
    required this.android,
  });

  const CapacidadeDispositivo.indisponivel({this.android = false})
    : totalRamBytes = 0,
      availRamBytes = 0,
      freeStorageBytes = 0,
      isLowRamDevice = true,
      is64Bit = false;

  /// Aparelhos vendidos como 4 GB costumam reportar ~3,4–3,8 GB em `totalMem`.
  /// Abaixo de 3,3 GB (aparelhos de 2–3 GB) o modelo local fica desabilitado.
  static const minRamModeloLocalBytes = 3300000000;

  /// Aparelhos vendidos como 6 GB+ (~5,2 GB+ em `totalMem`) rodam com folga.
  static const ramConfortavelBytes = 5200000000;

  /// Espaço livre mínimo para baixar um modelo compacto INT4 (~490 MB) com folga.
  /// Vale só antes do download: depois dele o espaço livre cai, e o modelo já
  /// baixado precisa continuar utilizável (e removível).
  static const minArmazenamentoBytes = 2000000000;

  final int totalRamBytes;
  final int availRamBytes;
  final int freeStorageBytes;
  final bool isLowRamDevice;
  final bool is64Bit;
  final bool android;

  double get totalRamGb => totalRamBytes / (1024 * 1024 * 1024);
  double get freeStorageGb => freeStorageBytes / (1024 * 1024 * 1024);

  bool get suportaModeloLocal =>
      android &&
      is64Bit &&
      !isLowRamDevice &&
      totalRamBytes >= minRamModeloLocalBytes;

  bool get espacoParaBaixar => freeStorageBytes >= minArmazenamentoBytes;

  bool get memoriaConfortavel =>
      suportaModeloLocal && totalRamBytes >= ramConfortavelBytes;

  String get resumoStatus {
    if (!android) {
      return 'Disponível apenas no Android (modo leve ativo na web).';
    }
    if (totalRamBytes <= 0) {
      return 'Não foi possível verificar a memória deste aparelho.';
    }
    final ram = totalRamGb.toStringAsFixed(1).replaceAll('.', ',');
    if (isLowRamDevice || totalRamBytes < minRamModeloLocalBytes) {
      return 'Desabilitado automaticamente ($ram GB de RAM — mínimo 4 GB).';
    }
    if (!is64Bit) {
      return 'Desabilitado automaticamente (requer Android 64-bit).';
    }
    if (!memoriaConfortavel) {
      return '$ram GB de RAM detectados — elegível apenas para modelo compacto.';
    }
    return '$ram GB de RAM detectados — aparelho elegível para IA local.';
  }
}

/// Consulta a capacidade de memória do Android via MethodChannel.
class DetectorCapacidade {
  DetectorCapacidade({MethodChannel? canal})
    : _canal = canal ?? const MethodChannel(_nomeCanal);

  static const _nomeCanal = 'br.com.contas.contas_simples/dispositivo';

  final MethodChannel _canal;

  Future<CapacidadeDispositivo> detectar() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const CapacidadeDispositivo.indisponivel(android: false);
    }
    try {
      final mapa = await _canal.invokeMapMethod<String, dynamic>(
        'capacidadeMemoria',
      );
      if (mapa == null) {
        return const CapacidadeDispositivo.indisponivel(android: true);
      }
      return CapacidadeDispositivo(
        totalRamBytes: (mapa['totalRamBytes'] as num?)?.toInt() ?? 0,
        availRamBytes: (mapa['availRamBytes'] as num?)?.toInt() ?? 0,
        freeStorageBytes: (mapa['freeStorageBytes'] as num?)?.toInt() ?? 0,
        isLowRamDevice: mapa['isLowRamDevice'] as bool? ?? true,
        is64Bit: mapa['is64Bit'] as bool? ?? false,
        android: true,
      );
    } on PlatformException {
      return const CapacidadeDispositivo.indisponivel(android: true);
    } on MissingPluginException {
      return const CapacidadeDispositivo.indisponivel(android: true);
    } on FlutterError {
      return const CapacidadeDispositivo.indisponivel(android: true);
    }
  }
}
