import 'dart:typed_data';

import 'backup_automatico.dart';

/// Na web não há pasta escolhida; o backup automático fica desligado.
class DestinoSaf implements DestinoBackup {
  @override
  Future<void> gravar(String pasta, String nome, Uint8List bytes) =>
      throw UnsupportedError('Backup em pasta não está disponível na web.');

  @override
  Future<List<ArquivoBackup>> listar(String pasta) =>
      throw UnsupportedError('Backup em pasta não está disponível na web.');

  @override
  Future<void> apagar(String uri) =>
      throw UnsupportedError('Backup em pasta não está disponível na web.');
}

Future<({String uri, String nome})?> escolherPastaSaf() async => null;
