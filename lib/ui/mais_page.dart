import 'package:flutter/material.dart';

import 'backup_page.dart';
import 'cartoes_page.dart';
import 'categorias_page.dart';
import 'contas_page.dart';
import 'perfil_page.dart';

class MaisPage extends StatelessWidget {
  const MaisPage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icone, String titulo, Widget destino) => ListTile(
          leading: Icon(icone),
          title: Text(titulo),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => destino)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView(children: [
        item(Icons.category_outlined, 'Categorias', const CategoriasPage()),
        item(Icons.account_balance_wallet_outlined, 'Contas', const ContasPage()),
        item(Icons.credit_card, 'Cartões de crédito', const CartoesPage()),
        const Divider(),
        item(Icons.backup_outlined, 'Backup e restauração', const BackupPage()),
        item(Icons.person_outline, 'Meu perfil', const PerfilPage()),
      ]),
    );
  }
}
