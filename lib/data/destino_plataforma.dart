// O Storage Access Framework só existe no Android (usa dart:ffi, que a web não tem).
export 'destino_saf_web.dart' if (dart.library.io) 'destino_saf.dart';
