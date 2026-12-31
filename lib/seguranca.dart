import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'data/repositorio.dart';

typedef Autenticador = Future<bool> Function(String motivo);
typedef VerificaSuporte = Future<bool> Function();

/// Bloqueio do app por biometria (ou PIN/padrão do aparelho como alternativa).
/// Protege apenas a tela: o banco e os arquivos de backup não são criptografados.
class Seguranca extends ChangeNotifier {
  Seguranca(
    this._repo, {
    Autenticador? autenticador,
    VerificaSuporte? suportado,
    this.tempoDeCarencia = const Duration(seconds: 15),
    bool? plataformaSuportada,
  }) : _autenticador = autenticador ?? _autenticarNoAparelho,
       _suportado = suportado ?? _aparelhoSuportado,
       plataformaSuportada = plataformaSuportada ?? !kIsWeb;

  static const _chave = 'biometria';
  static const _canal = MethodChannel(
    'br.com.contas.contas_simples/dispositivo',
  );

  final Repositorio _repo;
  final Autenticador _autenticador;
  final VerificaSuporte _suportado;

  /// Tempo em segundo plano tolerado antes de pedir a biometria de novo.
  final Duration tempoDeCarencia;

  /// Na web não há biometria; a opção some e o app nunca bloqueia.
  final bool plataformaSuportada;

  bool _ativo = false;
  bool _bloqueado = false;
  bool _autenticando = false;
  DateTime? _pausadoEm;

  bool get ativo => _ativo;
  bool get bloqueado => _bloqueado;

  static Future<bool> _autenticarNoAparelho(String motivo) =>
      LocalAuthentication().authenticate(
        localizedReason: motivo,
        persistAcrossBackgrounding: true,
      );

  static Future<bool> _aparelhoSuportado() async {
    final auth = LocalAuthentication();
    return await auth.isDeviceSupported() || await auth.canCheckBiometrics;
  }

  Future<void> _protegerTela(bool ativo) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _canal.invokeMethod('protecaoTela', {'ativo': ativo});
    } catch (_) {}
  }

  /// Lê a preferência salva; se ativa, o app já abre bloqueado.
  Future<void> carregar() async {
    final salvo = await _repo.obterPreferencia(_chave);
    _ativo = plataformaSuportada && salvo == '1';
    _bloqueado = _ativo;
    await _protegerTela(_ativo);
    notifyListeners();
  }

  Future<bool> _autenticar(String motivo) async {
    _autenticando = true;
    try {
      return await _autenticador(motivo);
    } catch (_) {
      return false;
    } finally {
      _autenticando = false;
    }
  }

  /// Liga o bloqueio depois de confirmar que a biometria funciona.
  /// Devolve uma mensagem de erro, ou null em caso de sucesso.
  Future<String?> ativar() async {
    if (!plataformaSuportada) return 'Indisponível nesta plataforma.';
    if (!await _suportado()) {
      return 'Este aparelho não tem biometria nem bloqueio de tela configurado.';
    }
    if (!await _autenticar('Confirme sua identidade para ativar o bloqueio')) {
      return 'Autenticação não confirmada.';
    }
    await _repo.salvarPreferencia(_chave, '1');
    _ativo = true;
    _bloqueado = false;
    await _protegerTela(true);
    notifyListeners();
    return null;
  }

  /// Desliga o bloqueio, exigindo a biometria. Devolve mensagem de erro ou null.
  Future<String?> desativar() async {
    if (!await _autenticar(
      'Confirme sua identidade para desativar o bloqueio',
    )) {
      return 'Autenticação não confirmada.';
    }
    await _repo.salvarPreferencia(_chave, '0');
    _ativo = false;
    _bloqueado = false;
    await _protegerTela(false);
    notifyListeners();
    return null;
  }

  /// Pede a biometria para liberar o app. Devolve true se desbloqueou.
  Future<bool> desbloquear() async {
    if (!_bloqueado) return true;
    if (!await _autenticar('Desbloqueie para abrir o Contas Simples')) {
      return false;
    }
    _bloqueado = false;
    notifyListeners();
    return true;
  }

  /// O app foi para segundo plano (não conta o próprio diálogo da biometria).
  void aoIrParaSegundoPlano() {
    if (_autenticando) return;
    _pausadoEm = DateTime.now();
  }

  /// O app voltou; bloqueia se ficou fora por mais que o tempo de carência.
  void aoVoltar() {
    final saiu = _pausadoEm;
    _pausadoEm = null;
    if (!_ativo || _autenticando || saiu == null) return;
    if (DateTime.now().difference(saiu) >= tempoDeCarencia) {
      _bloqueado = true;
      notifyListeners();
    }
  }
}
