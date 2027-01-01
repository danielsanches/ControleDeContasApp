import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Dados brutos de memória e hardware do aparelho. Quem decide tier e
/// elegibilidade é o catálogo (`InfoModeloLocal`).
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
  final int totalRamBytes;
  final int availRamBytes;
  final int freeStorageBytes;
  final bool isLowRamDevice;
  final bool is64Bit;
  final bool android;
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
