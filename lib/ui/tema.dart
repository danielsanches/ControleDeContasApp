import 'dart:ui';

import 'package:flutter/material.dart';

import 'util.dart';

/// Identidade visual do app: Sálvia / Jade sobre Obsidiana (escuro) e Neutro frio (claro),
/// com card hero translúcido (vidro fosco) e tipografia Outfit + Plus Jakarta Sans.
class Tema {
  static const fonteDisplay = 'Outfit';
  static const fonteCorpo = 'PlusJakartaSans';

  static const jadeClaro = Color(0xFF117A72);
  static const jadeEscuro = Color(0xFF148A80);
  static const auraClaro1 = Color(0xFF12A298);
  static const auraClaro2 = Color(0xFF0E7070);
  static const auraEscuro1 = Color(0xFF148E84);
  static const auraEscuro2 = Color(0xFF0E5458);

  static const _raio = 16.0;

  static const numerosTabulares = [FontFeature.tabularFigures()];

  static TextStyle estiloDisplay({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w700,
    double? letterSpacing,
    Color? color,
  }) => TextStyle(
    fontFamily: fonteDisplay,
    fontSize: fontSize,
    fontWeight: fontWeight,
    letterSpacing: letterSpacing,
    color: color,
    fontFeatures: numerosTabulares,
  );

  static ThemeData claro() => _montar(Brightness.light);
  static ThemeData escuro() => _montar(Brightness.dark);

  static ThemeData _montar(Brightness brilho) {
    final escuro = brilho == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: escuro ? jadeEscuro : jadeClaro,
      brightness: brilho,
    );
    final esquema = escuro
        ? base.copyWith(
            primary: jadeEscuro,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFF163332),
            onPrimaryContainer: const Color(0xFF8CE2D8),
            secondary: const Color(0xFF3CC6B0),
            onSecondary: const Color(0xFF071A18),
            secondaryContainer: const Color(0xFF1A2A2A),
            onSecondaryContainer: const Color(0xFFB5E6DF),
            tertiary: const Color(0xFF668B8C),
            surface: const Color(0xFF131618),
            surfaceContainerHighest: const Color(0xFF1B2023),
            onSurface: const Color(0xFFF3F6F7),
            onSurfaceVariant: const Color(0xFF859096),
            outlineVariant: const Color(0xFF22272B),
            error: const Color(0xFFE06C75),
            onError: Colors.white,
          )
        : base.copyWith(
            primary: jadeClaro,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFD9EFEA),
            onPrimaryContainer: const Color(0xFF0B4B46),
            secondary: const Color(0xFF117A72),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFE6F1F0),
            onSecondaryContainer: const Color(0xFF103B38),
            tertiary: const Color(0xFF4D6B6E),
            surface: Colors.white,
            surfaceContainerHighest: const Color(0xFFF0F3F3),
            onSurface: const Color(0xFF111516),
            onSurfaceVariant: const Color(0xFF606D70),
            outlineVariant: const Color(0xFFE2E7E7),
            error: const Color(0xFFD65662),
            onError: Colors.white,
          );

    final fundo = escuro ? const Color(0xFF0B0D0E) : const Color(0xFFEEF3F3);
    final borda = esquema.outlineVariant;
    final navIndicador = escuro
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFEFF2F2);
    final navAtivo = escuro ? Colors.white : const Color(0xFF111516);

    OutlineInputBorder campo(Color cor, [double largura = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cor, width: largura),
        );

    final forma14 = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final pilula = const StadiumBorder();

    return ThemeData(
      useMaterial3: true,
      fontFamily: fonteCorpo,
      colorScheme: esquema,
      scaffoldBackgroundColor: fundo,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: fundo,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: esquema.onSurface),
        titleTextStyle: estiloDisplay(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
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
        fillColor: escuro ? const Color(0xFF131618) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: campo(borda),
        enabledBorder: campo(borda),
        focusedBorder: campo(esquema.primary, 1.8),
        errorBorder: campo(esquema.error),
        focusedErrorBorder: campo(esquema.error, 1.8),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 22),
          shape: pilula,
          textStyle: const TextStyle(
            fontFamily: fonteCorpo,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
          shape: pilula,
          side: BorderSide(color: borda),
          foregroundColor: esquema.onSurface,
          textStyle: const TextStyle(
            fontFamily: fonteCorpo,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: forma14,
          textStyle: const TextStyle(
            fontFamily: fonteCorpo,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: forma14,
          side: BorderSide(color: borda),
          selectedBackgroundColor: esquema.onSurface,
          selectedForegroundColor: fundo,
          foregroundColor: esquema.onSurfaceVariant,
          visualDensity: VisualDensity.comfortable,
          textStyle: const TextStyle(
            fontFamily: fonteCorpo,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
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
        indicatorColor: navIndicador,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (estados) => IconThemeData(
            color: estados.contains(WidgetState.selected)
                ? navAtivo
                : esquema.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (estados) => TextStyle(
            fontFamily: fonteCorpo,
            fontSize: 11.5,
            fontWeight: estados.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: estados.contains(WidgetState.selected)
                ? navAtivo
                : esquema.onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: esquema.surface,
        indicatorColor: navIndicador,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        selectedIconTheme: IconThemeData(color: navAtivo),
        unselectedIconTheme: IconThemeData(color: esquema.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          fontFamily: fonteCorpo,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: navAtivo,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: fonteCorpo,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: esquema.onSurfaceVariant,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 3,
        backgroundColor: esquema.onSurface,
        foregroundColor: fundo,
        shape: const CircleBorder(),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: forma14,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: esquema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: esquema.surface,
        showDragHandle: true,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: DividerThemeData(color: borda, space: 1, thickness: 1),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((estados) {
          if (estados.contains(WidgetState.selected)) return Colors.white;
          return escuro ? const Color(0xFFB5BFC6) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((estados) {
          if (estados.contains(WidgetState.selected)) return esquema.primary;
          return escuro ? const Color(0xFF272E33) : const Color(0xFFCFDADA);
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((estados) {
          if (estados.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return escuro ? const Color(0xFF3A434A) : const Color(0xFFBCCACA);
        }),
        trackOutlineWidth: WidgetStateProperty.all(1),
      ),
    );
  }
}

/// Cores semânticas que se adaptam ao tema claro/escuro.
extension CoresFinanceiras on BuildContext {
  bool get _escuro => Theme.of(this).brightness == Brightness.dark;

  Color get corReceita =>
      _escuro ? const Color(0xFF3CC6B0) : const Color(0xFF117A72);
  Color get corDespesa =>
      _escuro ? const Color(0xFFE06C75) : const Color(0xFFD65662);
  Color get corPendente =>
      _escuro ? const Color(0xFFE5B054) : const Color(0xFFC28518);
  Color get corSuave => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get corIconeNeutro =>
      _escuro ? const Color(0xFFE7ECEE) : const Color(0xFF1F2628);
  Color get corFundoIcone =>
      Theme.of(this).colorScheme.surfaceContainerHighest;
}

/// Aura suave em Sálvia / Jade restrita ao topo da tela (atrás do card hero).
class FundoAuraTopo extends StatelessWidget {
  const FundoAuraTopo({super.key, required this.child, this.cor});
  final Widget child;

  /// Cor opcional para tintar suavemente a aura (ex.: cor do cartão na fatura).
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final c1 = cor ?? (escuro ? Tema.auraEscuro1 : Tema.auraClaro1);
    final c2 = cor != null
        ? Color.lerp(cor, escuro ? Colors.black : Tema.auraClaro2, 0.35)!
        : (escuro ? Tema.auraEscuro2 : Tema.auraClaro2);

    return Stack(
      children: [
        Positioned(
          top: -90,
          right: -50,
          child: IgnorePointer(
            child: Container(
              width: 300,
              height: 270,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c1.withValues(alpha: escuro ? 0.40 : 0.36),
                    c1.withValues(alpha: escuro ? 0.14 : 0.12),
                    c1.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.52, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: -60,
          left: -70,
          child: IgnorePointer(
            child: Container(
              width: 240,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c2.withValues(alpha: escuro ? 0.26 : 0.20),
                    c2.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Card principal em vidro fosco translúcido com blur sutil sobre a aura do topo.
class FaixaDestaque extends StatelessWidget {
  const FaixaDestaque({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.cor,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Cor opcional para tintar delicadamente o vidro (ex.: cartão na fatura).
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escuro = tema.brightness == Brightness.dark;
    final esquema = tema.colorScheme;

    final gradiente = escuro
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              cor != null
                  ? Color.lerp(Colors.white, cor, 0.25)!.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.08),
              const Color(0xFF101718).withValues(alpha: 0.56),
            ],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.72),
              (cor != null
                      ? Color.lerp(Colors.white, cor, 0.12)!
                      : Colors.white)
                  .withValues(alpha: 0.46),
            ],
          );

    final borda = escuro
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.white.withValues(alpha: 0.92);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: escuro
                ? Colors.black.withValues(alpha: 0.28)
                : const Color(0xFF0E2424).withValues(alpha: 0.07),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: gradiente,
              border: Border.all(color: borda, width: 1),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: esquema.onSurface),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Exibe um valor monetário em destaque com parte inteira forte e centavos suaves.
class ValorMoedaDestaque extends StatelessWidget {
  const ValorMoedaDestaque({
    super.key,
    required this.valor,
    this.tamanho = 34,
    this.cor,
  });
  final int valor;
  final double tamanho;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final texto = formatarMoeda(valor);
    final idx = texto.lastIndexOf(',');
    final corBase = cor ?? Theme.of(context).colorScheme.onSurface;

    if (idx < 0) {
      return Text(
        texto,
        style: Tema.estiloDisplay(
          fontSize: tamanho,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: corBase,
        ),
      );
    }

    final inteiro = texto.substring(0, idx);
    final centavos = texto.substring(idx);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: inteiro,
              style: Tema.estiloDisplay(
                fontSize: tamanho,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                color: corBase,
              ),
            ),
            TextSpan(
              text: centavos,
              style: Tema.estiloDisplay(
                fontSize: tamanho * 0.58,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: corBase.withValues(alpha: 0.48),
              ),
            ),
          ],
        ),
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
