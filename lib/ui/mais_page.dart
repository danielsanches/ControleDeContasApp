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
    Widget item(IconData icone, Color cor, String titulo, String subtitulo, Widget destino) =>
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icone, color: cor),
          ),
          title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitulo, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => destino)),
        );

    Widget grupo(String titulo, List<Widget> itens) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Text(titulo.toUpperCase(),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (var i = 0; i < itens.length; i++) ...[
                  if (i > 0) const Divider(indent: 70),
                  itens[i],
                ],
              ]),
            ),
          ],
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        grupo('Cadastros', [
          item(Icons.category_rounded, const Color(0xFF8B5CF6), 'Categorias',
              'Organize receitas e despesas', const CategoriasPage()),
          item(Icons.account_balance_wallet_rounded, const Color(0xFF0E9F6E), 'Contas',
              'Onde seu dinheiro fica', const ContasPage()),
          item(Icons.credit_card_rounded, const Color(0xFFF97316), 'Cartões de crédito',
              'Despesas no cartão', const CartoesPage()),
        ]),
        const SizedBox(height: 22),
        grupo('Dados', [
          item(Icons.cloud_sync_rounded, const Color(0xFF3B82F6), 'Backup e restauração',
              'Salve ou recupere seus dados', const BackupPage()),
          item(Icons.person_rounded, const Color(0xFF64748B), 'Meu perfil',
              'Nome e e-mail', const PerfilPage()),
        ]),
      ]),
    );
  }
}
