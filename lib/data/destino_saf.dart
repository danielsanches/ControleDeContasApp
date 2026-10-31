import 'dart:typed_data';

import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';

import 'backup_automatico.dart';

/// Pasta escolhida pelo usuário no Android (Storage Access Framework), que pode
/// ser uma pasta sincronizada pelo Google Drive ou OneDrive.
class DestinoSaf implements DestinoBackup {
  final _stream = SafStream();
  final _util = SafUtil();

  @override
  Future<void> gravar(String pasta, String nome, Uint8List bytes) async {
    await _stream.writeFileBytes(
      pasta,
      nome,
      'application/json',
      bytes,
      overwrite: true,
    );
  }

  @override
  Future<List<ArquivoBackup>> listar(String pasta) async => [
    for (final f in await _util.list(pasta))
      if (!f.isDir) ArquivoBackup(f.name, f.uri),
  ];

  @override
  Future<void> apagar(String uri) => _util.delete(uri, false);
}

/// Abre o seletor de pasta do sistema, com permissão de escrita persistente.
Future<({String uri, String nome})?> escolherPastaSaf() async {
  final pasta = await SafUtil().pickDirectory(
    writePermission: true,
    persistablePermission: true,
  );
  return pasta == null ? null : (uri: pasta.uri, nome: pasta.name);
}
