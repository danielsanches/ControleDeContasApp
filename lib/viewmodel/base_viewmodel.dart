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
  bool _ativo = true;
  bool _pendente = false;

  bool get descartado => _descartado;
  bool get ativo => _ativo;
  bool get pendente => _pendente;

  /// Sobrescreva para recarregar o estado quando `mudancas` notificar.
  Future<void> carregar() async {}

  /// Permite que abas inativas adiem recargas até ficarem visíveis.
  void definirAtivo(bool ativo) {
    if (_ativo == ativo) return;
    _ativo = ativo;
    if (_ativo && _pendente && !_descartado) {
      _pendente = false;
      carregar();
    }
  }

  /// Marca que a aba precisa recarregar ao ser ativada (ou carrega já se ativa).
  void marcarPendente() {
    if (_descartado) return;
    if (_ativo) {
      carregar();
    } else {
      _pendente = true;
    }
  }

  void _aoMudar() {
    if (_descartado) return;
    if (!_ativo) {
      _pendente = true;
      return;
    }
    carregar();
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
