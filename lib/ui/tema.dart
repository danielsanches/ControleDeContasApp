import 'package:flutter/material.dart';

/// Identidade visual do app: verde esmeralda, superfícies suaves e cantos arredondados.
class Tema {
  static const verdeMarca = Color(0xFF0E9F6E);
  static const verdeEscuro = Color(0xFF065F46);

  static const _raio = 16.0;

  static ThemeData claro() => _montar(Brightness.light);
  static ThemeData escuro() => _montar(Brightness.dark);

  static ThemeData _montar(Brightness brilho) {
    final escuro = brilho == Brightness.dark;
    final esquema = ColorScheme.fromSeed(
      seedColor: verdeMarca,
      brightness: brilho,
      surface: escuro ? const Color(0xFF111A16) : Colors.white,
    );
    final fundo = escuro ? const Color(0xFF0B120F) : const Color(0xFFF3F7F5);
    final borda = esquema.outlineVariant.withValues(alpha: escuro ? 0.5 : 0.7);

    OutlineInputBorder campo(Color cor, [double largura = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cor, width: largura),
        );

    final forma14 = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      scaffoldBackgroundColor: fundo,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: fundo,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: esquema.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: esquema.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_raio + 4),
          side: BorderSide(color: borda),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: escuro ? const Color(0xFF16221C) : const Color(0xFFF8FAF9),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: campo(borda),
        enabledBorder: campo(borda),
        focusedBorder: campo(esquema.primary, 2),
        errorBorder: campo(esquema.error),
        focusedErrorBorder: campo(esquema.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
          shape: forma14,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
          shape: forma14,
          side: BorderSide(color: borda),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: forma14),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: forma14,
          side: BorderSide(color: borda),
          visualDensity: VisualDensity.comfortable,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: esquema.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: esquema.primaryContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (estados) => TextStyle(
            fontSize: 12,
            fontWeight: estados.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: esquema.surface,
        indicatorColor: esquema.primaryContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        backgroundColor: esquema.primary,
        foregroundColor: esquema.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: forma14,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        showDragHandle: true,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: DividerThemeData(color: borda, space: 1, thickness: 1),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}

/// Cores semânticas que se adaptam ao tema claro/escuro.
extension CoresFinanceiras on BuildContext {
  bool get _escuro => Theme.of(this).brightness == Brightness.dark;

  Color get corReceita =>
      _escuro ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  Color get corDespesa =>
      _escuro ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  Color get corPendente =>
      _escuro ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get corSuave => Theme.of(this).colorScheme.onSurfaceVariant;
}

/// Faixa em degradê usada nos destaques (Início e Lançamentos).
class FaixaDestaque extends StatelessWidget {
  const FaixaDestaque({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.cor,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Cor do degradê; por padrão, o verde da marca.
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cor == null ? Tema.verdeEscuro : Color.lerp(cor, Colors.black, 0.4)!,
            cor ?? Tema.verdeMarca,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: (cor ?? Tema.verdeMarca).withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: child,
      ),
    );
  }
}

/// Pequeno rótulo arredondado ("Fixa", "Pendente", "2/5"...).
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {super.key, required this.cor});
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(color: cor, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
