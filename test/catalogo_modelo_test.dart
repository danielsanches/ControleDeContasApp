import 'package:contas_simples/data/capacidade_dispositivo.dart';
import 'package:contas_simples/data/motor_ia_local.dart';
import 'package:flutter_test/flutter_test.dart';

CapacidadeDispositivo _cap({
  required int ram,
  int livre = 8000000000,
  bool lowRam = false,
  bool is64Bit = true,
  bool android = true,
}) => CapacidadeDispositivo(
  totalRamBytes: ram,
  availRamBytes: ram ~/ 2,
  freeStorageBytes: livre,
  isLowRamDevice: lowRam,
  is64Bit: is64Bit,
  android: android,
);

void main() {
  group('Catalogo de modelos por tier', () {
    test('aparelho de 4 GB nao recebe tier', () {
      final cap = _cap(ram: 4000000000);
      expect(InfoModeloLocal.paraDispositivo(cap), isNull);
      expect(InfoModeloLocal.resumoStatus(cap), contains('mínimo 6 GB'));
    });

    test('aparelho de 6 GB recebe Qwen3.5 2B', () {
      final cap = _cap(ram: 6000000000);
      expect(InfoModeloLocal.paraDispositivo(cap), InfoModeloLocal.qwen352b);
      expect(InfoModeloLocal.resumoStatus(cap), contains('Qwen3.5 2B'));
    });

    test('limiar de 6 GB e inclusivo (5,2e9)', () {
      expect(
        InfoModeloLocal.paraDispositivo(_cap(ram: 5200000000)),
        InfoModeloLocal.qwen352b,
      );
    });

    test('aparelho de 8 GB recebe Gemma 4 E2B', () {
      final cap = _cap(ram: 8000000000);
      expect(InfoModeloLocal.paraDispositivo(cap), InfoModeloLocal.gemma4e2b);
      expect(InfoModeloLocal.resumoStatus(cap), contains('Gemma 4 E2B'));
    });

    test('limiar de 8 GB e inclusivo (7e9)', () {
      expect(
        InfoModeloLocal.paraDispositivo(_cap(ram: 7000000000)),
        InfoModeloLocal.gemma4e2b,
      );
    });

    test('rejeita lowRam, 32-bit e nao-Android mesmo com RAM sobrando', () {
      expect(
        InfoModeloLocal.paraDispositivo(_cap(ram: 8000000000, lowRam: true)),
        isNull,
      );
      final statusLowRam = InfoModeloLocal.resumoStatus(
        _cap(ram: 8000000000, lowRam: true),
      );
      expect(statusLowRam, contains('low-RAM'));
      expect(statusLowRam, isNot(contains('mínimo 6 GB')));
      expect(
        InfoModeloLocal.paraDispositivo(_cap(ram: 8000000000, is64Bit: false)),
        isNull,
      );
      expect(
        InfoModeloLocal.paraDispositivo(_cap(ram: 8000000000, android: false)),
        isNull,
      );
      expect(
        InfoModeloLocal.resumoStatus(_cap(ram: 8000000000, is64Bit: false)),
        contains('64-bit'),
      );
    });

    test('espaco livre minimo por tier bloqueia so o download', () {
      final aparelho6 = _cap(ram: 6000000000, livre: 2999999999);
      final modelo6 = InfoModeloLocal.paraDispositivo(aparelho6)!;
      expect(modelo6, InfoModeloLocal.qwen352b);
      expect(
        aparelho6.freeStorageBytes >= modelo6.armazenamentoMinimoBytes,
        isFalse,
      );
      expect(
        _cap(ram: 6000000000, livre: 3000000000).freeStorageBytes >=
            modelo6.armazenamentoMinimoBytes,
        isTrue,
      );

      final aparelho8 = _cap(ram: 8000000000, livre: 4999999999);
      final modelo8 = InfoModeloLocal.paraDispositivo(aparelho8)!;
      expect(modelo8, InfoModeloLocal.gemma4e2b);
      expect(
        aparelho8.freeStorageBytes >= modelo8.armazenamentoMinimoBytes,
        isFalse,
      );
      expect(
        _cap(ram: 8000000000, livre: 5000000000).freeStorageBytes >=
            modelo8.armazenamentoMinimoBytes,
        isTrue,
      );
    });

    test('catalogo aponta para revisao fixa e contexto limitado', () {
      for (final m in InfoModeloLocal.catalogo) {
        expect(m.url, contains('/resolve/${m.revisao}/'));
        expect(m.url, isNot(contains('/main/')));
        expect(m.contextoMaximo, 4096);
        expect(m.sha256, hasLength(64));
        expect(m.armazenamentoMinimoBytes, greaterThan(m.tamanhoBytes));
        expect(m.licenca, 'Apache 2.0');
        expect(m.urlLicenca, startsWith('https://'));
        expect(m.urlLicenca, isNot(contains('/main/')));
      }
    });
  });
}
