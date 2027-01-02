import 'package:flutter/foundation.dart';

import 'motor_ia_local.dart';

/// Stub usado na Web (onde a IA avançada via llama.cpp nativo não é ativada).
class MotorIaNativo implements MotorIaLocal {
  @override
  final ValueNotifier<EstadoModeloLocal> estado = ValueNotifier(
    EstadoModeloLocal.indisponivel,
  );

  @override
  final ValueNotifier<double> progressoDownload = ValueNotifier(0);

  @override
  String? get ultimoErro => null;

  @override
  bool get removeuLegado => false;

  @override
  void configurarModelo(InfoModeloLocal modelo) {}

  @override
  Future<void> inicializar() async {}

  @override
  Future<void> baixarModelo() async {}

  @override
  void cancelarDownload() {}

  @override
  Future<void> removerModelo() async {}

  @override
  Future<String?> gerarTexto({
    required String sistema,
    required String prompt,
    int maxTokens = 220,
    double? temperatura,
  }) async => null;

  @override
  Future<void> liberarMemoria() async {}
}

MotorIaLocal criarMotorIaLocal() => MotorIaNativo();
