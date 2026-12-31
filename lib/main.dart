import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app.dart';
import 'data/backup_tarefa.dart';
import 'ui/bloqueio.dart';
import 'ui/home_page.dart';
import 'ui/lancamentos_page.dart';
import 'ui/mais_page.dart';
import 'ui/relatorios_page.dart';
import 'ui/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) databaseFactory = databaseFactoryFfiWebNoWebWorker;
  await initializeDateFormatting('pt_BR');
  try {
    await App.iniciar();
  } catch (e, pilha) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                'Não foi possível abrir o banco de dados.\n\n$e\n\n$pilha',
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  runApp(const ContasSimplesApp());
  _backupSemanal();
}

/// Registra a tarefa em segundo plano e, como garantia (o sistema pode atrasá-la),
/// faz o backup ao abrir o app se estiver vencido. Falhas ficam na tela de backup.
Future<void> _backupSemanal() async {
  if (!backupAutomaticoDisponivel) return;
  try {
    await iniciarTarefaDeBackup();
    final e = await app.automatico.estado();
    if (e.ativo) {
      await agendarBackupSemanal(true);
      await app.automatico.executarSeVencido();
    }
  } catch (_) {}
}

class ContasSimplesApp extends StatelessWidget {
  const ContasSimplesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: app.tema,
      builder: (context, modo, _) => MaterialApp(
        title: 'Contas Simples',
        debugShowCheckedModeBanner: false,
        theme: Tema.claro(),
        darkTheme: Tema.escuro(),
        themeMode: modo,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => BloqueioBiometrico(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: child,
            ),
          ),
        ),
        home: const Principal(),
      ),
    );
  }
}

class Principal extends StatefulWidget {
  const Principal({super.key});

  @override
  State<Principal> createState() => _PrincipalState();
}

class _PrincipalState extends State<Principal> with WidgetsBindingObserver {
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      app.assistente.liberarMemoria();
    }
  }

  @override
  void didHaveMemoryPressure() {
    app.assistente.liberarMemoria();
  }

  static const _destinos = <(IconData, IconData, String)>[
    (Icons.home_outlined, Icons.home, 'Início'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'Lançamentos'),
    (Icons.pie_chart_outline, Icons.pie_chart, 'Relatórios'),
    (Icons.menu, Icons.menu, 'Mais'),
  ];

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 700;
    final paginas = <Widget>[
      HomePage(ativo: _aba == 0),
      LancamentosPage(ativo: _aba == 1),
      RelatoriosPage(ativo: _aba == 2),
      const MaisPage(),
    ];
    final corpo = IndexedStack(index: _aba, children: paginas);

    if (largo) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _aba,
              onDestinationSelected: (i) => setState(() => _aba = i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinos)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: corpo),
          ],
        ),
      );
    }

    return Scaffold(
      body: corpo,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _aba,
          onDestinationSelected: (i) => setState(() => _aba = i),
          destinations: [
            for (final d in _destinos)
              NavigationDestination(
                icon: Icon(d.$1),
                selectedIcon: Icon(d.$2),
                label: d.$3,
              ),
          ],
        ),
      ),
    );
  }
}
