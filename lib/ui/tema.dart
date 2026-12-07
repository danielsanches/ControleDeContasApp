import 'package:flutter/material.dart';

/// Identidade visual do app: verde menta suave, neutros leves e cantos arredondados.
class Tema {
  static const verdeMarca = Color(0xFF66B283);
  static const verdeEscuro = Color(0xFF5AA476);
  static const verdeClaro = Color(0xFF77C192);
  static const verdeEscuroNoite = Color(0xFF437A58);
  static const verdeMarcaNoite = Color(0xFF5D9B74);

  static const _raio = 16.0;

  static ThemeData claro() => _montar(Brightness.light);
  static ThemeData escuro() => _montar(Brightness.dark);

  static ThemeData _montar(Brightness brilho) {
    final escuro = brilho == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: verdeMarca,
      brightness: brilho,
    );
    final esquema = escuro
        ? base.copyWith(
            primary: const Color(0xFF77C091),
            onPrimary: const Color(0xFF1A241E),
            primaryContainer: const Color(0xFF33473C),
            onPrimaryContainer: const Color(0xFFCDEBD8),
            surface: const Color(0xFF2E3230),
            onSurface: const Color(0xFFF0F3F1),
            onSurfaceVariant: const Color(0xFFA4B0AA),
            outlineVariant: const Color(0xFF3E4341),
            error: const Color(0xFFE88383),
          )
        : base.copyWith(
            primary: verdeMarca,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFE3F3E9),
            onPrimaryContainer: const Color(0xFF234D34),
            surface: Colors.white,
            onSurface: const Color(0xFF2B3530),
            onSurfaceVariant: const Color(0xFF6E7F76),
            outlineVariant: const Color(0xFFE2EBE5),
            error: const Color(0xFFE07575),
          );
    final fundo = escuro ? const Color(0xFF232625) : const Color(0xFFF6F9F7);
    final borda = esquema.outlineVariant;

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
        fillColor: escuro ? const Color(0xFF282C2A) : const Color(0xFFF9FBFA),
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
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
          shape: forma14,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
          shape: forma14,
          side: BorderSide(color: esquema.primary.withValues(alpha: 0.45)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          shape: forma14,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: forma14,
          side: BorderSide(color: borda),
          visualDensity: VisualDensity.comfortable,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: forma14,
        side: BorderSide(color: borda),
        backgroundColor: esquema.surface,
        selectedColor: esquema.primaryContainer,
        checkmarkColor: esquema.onPrimaryContainer,
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: esquema.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: esquema.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
        shape: const CircleBorder(),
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
      _escuro ? const Color(0xFF77C091) : const Color(0xFF58A876);
  Color get corDespesa =>
      _escuro ? const Color(0xFFE88383) : const Color(0xFFE07575);
  Color get corPendente =>
      _escuro ? const Color(0xFFE5B25C) : const Color(0xFFDCA042);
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
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final inicio = cor == null
        ? (escuro ? Tema.verdeEscuroNoite : Tema.verdeEscuro)
        : Color.lerp(cor, Colors.black, 0.35)!;
    final fim = cor ?? (escuro ? Tema.verdeMarcaNoite : Tema.verdeClaro);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [inicio, fim],
        ),
        boxShadow: [
          BoxShadow(
            color: (escuro ? Colors.black : (cor ?? Tema.verdeMarca))
                .withValues(alpha: escuro ? 0.28 : 0.20),
            blurRadius: 18,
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
