// O motor nativo usa dart:io e llamadart; na Web usa stub leve.
export 'motor_ia_web.dart' if (dart.library.io) 'motor_ia_nativo.dart';
