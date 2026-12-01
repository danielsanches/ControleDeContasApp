import 'package:flutter/foundation.dart';

/// Base para ViewModels com recarga automática quando os dados mudam e
/// proteção contra notificações após `dispose`.
abstract class BaseViewModel extends ChangeNotifier {
  BaseViewModel({ValueListenable<int>? mudancas}) {
    _mudancas = mudancas;
    _mudancas?.addListener(_aoMudar);
  }

  ValueListenable<int>? _mudancas;
  bool _descartado = false;

  bool get descartado => _descartado;

  /// Sobrescreva para recarregar o estado quando `mudancas` notificar.
  Future<void> carregar() async {}

  void _aoMudar() {
    if (!_descartado) carregar();
  }

  /// Notifica ouvintes apenas se o ViewModel ainda não foi descartado.
  void notificar() {
    if (!_descartado) notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    _mudancas?.removeListener(_aoMudar);
    super.dispose();
  }
}
