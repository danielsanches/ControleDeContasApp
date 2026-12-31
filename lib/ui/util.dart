import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final _data = DateFormat('dd/MM/yyyy', 'pt_BR');

String formatarMoeda(int centavos) => _moeda.format(centavos / 100);
String formatarData(DateTime d) => _data.format(d);

String nomeMes(int mes) {
  const nomes = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];
  return nomes[mes - 1];
}

Color corDe(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

String hexDe(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

const coresDisponiveis = [
  '#148a80',
  '#3cc6b0',
  '#1a9b90',
  '#668b8c',
  '#e06c75',
  '#f082ac',
  '#f09a6e',
  '#e5b054',
  '#d8c055',
  '#74bc8c',
  '#6baed6',
  '#5d8ec2',
  '#8789d4',
  '#a689ce',
  '#8d99ae',
  '#52606d',
];

const _icones = <String, IconData>{
  'bi-tag': Icons.sell_outlined,
  'bi-tags': Icons.sell,
  'bi-wallet2': Icons.account_balance_wallet_outlined,
  'bi-cart3': Icons.shopping_cart_outlined,
  'bi-bag': Icons.shopping_bag_outlined,
  'bi-basket': Icons.shopping_basket_outlined,
  'bi-shop': Icons.storefront_outlined,
  'bi-receipt': Icons.receipt_long_outlined,
  'bi-credit-card': Icons.credit_card,
  'bi-cash-coin': Icons.paid_outlined,
  'bi-currency-dollar': Icons.attach_money,
  'bi-cash': Icons.payments_outlined,
  'bi-cash-stack': Icons.payments,
  'bi-piggy-bank': Icons.savings_outlined,
  'bi-graph-up-arrow': Icons.trending_up,
  'bi-bank': Icons.account_balance_outlined,
  'bi-egg-fried': Icons.egg_alt_outlined,
  'bi-cup-straw': Icons.local_bar_outlined,
  'bi-cup-hot': Icons.coffee_outlined,
  'bi-cake2': Icons.cake_outlined,
  'bi-apple': Icons.apple,
  'bi-house': Icons.home_outlined,
  'bi-building': Icons.apartment,
  'bi-lightbulb': Icons.lightbulb_outline,
  'bi-tools': Icons.build_outlined,
  'bi-wrench': Icons.handyman_outlined,
  'bi-car-front': Icons.directions_car_outlined,
  'bi-bus-front': Icons.directions_bus_outlined,
  'bi-train-front': Icons.train_outlined,
  'bi-airplane': Icons.flight,
  'bi-truck': Icons.local_shipping_outlined,
  'bi-bicycle': Icons.pedal_bike,
  'bi-fuel-pump': Icons.local_gas_station_outlined,
  'bi-geo-alt': Icons.place_outlined,
  'bi-briefcase': Icons.work_outline,
  'bi-mortarboard': Icons.school_outlined,
  'bi-book': Icons.menu_book_outlined,
  'bi-journal-text': Icons.article_outlined,
  'bi-heart': Icons.favorite_border,
  'bi-heart-pulse': Icons.monitor_heart_outlined,
  'bi-hospital': Icons.local_hospital_outlined,
  'bi-capsule': Icons.medication_outlined,
  'bi-activity': Icons.show_chart,
  'bi-scissors': Icons.content_cut,
  'bi-bag-heart': Icons.shopping_bag,
  'bi-umbrella': Icons.beach_access_outlined,
  'bi-droplet': Icons.water_drop_outlined,
  'bi-phone': Icons.smartphone,
  'bi-wifi': Icons.wifi,
  'bi-envelope': Icons.mail_outline,
  'bi-chat-dots': Icons.chat_bubble_outline,
  'bi-person': Icons.person_outline,
  'bi-people': Icons.people_outline,
  'bi-paw': Icons.pets,
  'bi-flower1': Icons.local_florist_outlined,
  'bi-tree': Icons.park_outlined,
  'bi-gift': Icons.card_giftcard,
  'bi-balloon': Icons.celebration_outlined,
  'bi-star': Icons.star_border,
  'bi-bookmark': Icons.bookmark_border,
  'bi-trophy': Icons.emoji_events_outlined,
  'bi-controller': Icons.sports_esports_outlined,
  'bi-dice-5': Icons.casino_outlined,
  'bi-music-note-beamed': Icons.music_note,
  'bi-film': Icons.movie_outlined,
  'bi-camera': Icons.photo_camera_outlined,
  'bi-sun': Icons.wb_sunny_outlined,
  'bi-snow': Icons.ac_unit,
  'bi-cloud': Icons.cloud_outlined,
  'bi-palette': Icons.palette_outlined,
  'bi-shield-check': Icons.verified_user_outlined,
  'bi-list-ul': Icons.list,
  'bi-three-dots': Icons.more_horiz,
  'bi-arrow-left-right': Icons.swap_horiz,
};

/// Nomes de ícone no padrão do sistema web (Bootstrap Icons), na ordem do seletor.
List<String> get nomesIcones => _icones.keys
    .where((k) => k != 'bi-cash-stack' && k != 'bi-arrow-left-right')
    .toList();

IconData iconeDe(String nome) => _icones[nome] ?? Icons.sell_outlined;

/// Teto seguro de entrada em centavos: R$ 999.999.999,99 (11 dígitos).
const maxDigitosMoeda = 11;
const maxCentavosMoeda = 99999999999;

int _centavosDosDigitos(String texto) {
  var digitos = texto.replaceAll(RegExp(r'\D'), '');
  if (digitos.length > maxDigitosMoeda) {
    digitos = digitos.substring(0, maxDigitosMoeda);
  }
  final valor = int.tryParse(digitos) ?? 0;
  return valor > maxCentavosMoeda ? maxCentavosMoeda : valor;
}

/// Campo de valor em moeda: os dígitos digitados entram pela direita (centavos).
class MoedaFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final centavos = _centavosDosDigitos(novo.text);
    final texto = NumberFormat.decimalPatternDigits(
      locale: 'pt_BR',
      decimalDigits: 2,
    ).format(centavos / 100);
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

String textoMoedaDe(int centavos) => NumberFormat.decimalPatternDigits(
  locale: 'pt_BR',
  decimalDigits: 2,
).format(centavos / 100);

int centavosDe(String texto) => _centavosDosDigitos(texto);

void mostrarMensagem(BuildContext context, String texto, {bool erro = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: erro ? Theme.of(context).colorScheme.error : null,
      ),
    );
}

Future<bool> confirmar(
  BuildContext context,
  String titulo,
  String mensagem, {
  String acao = 'Confirmar',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(mensagem),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(acao),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Pergunta o alcance de uma ação num lançamento que se repete.
/// true = este e os próximos; false = apenas este; null = cancelar.
Future<bool?> perguntarEscopo(BuildContext context, {required String acao}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: const Text(
        'Este lançamento se repete em outras datas. O que deseja fazer?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Este e os próximos'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('$acao apenas este'),
        ),
      ],
    ),
  );
}
