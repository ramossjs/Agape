import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'account_service.dart';
import 'firebase_options.dart';
import 'registration_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const AgapeApp());
}

const green = Color(0xFF104D3C);
const cream = Color(0xFFF7F8F3);
const lime = Color(0xFFEAF2E5);
const orange = Color(0xFFEE8D42);

bool get mobilePreview =>
    !kIsWeb || Uri.base.queryParameters['mode'] == 'mobile';

double _roundCoordinate(double coordinate) => (coordinate * 100).round() / 100;

enum UserRole { usuario, comercio, banco, admin, moderador }

class Offer {
  final String id, name, merchant, category, units, allergens, storage, address;
  final double kg, price, original;
  final int categoryCode;
  final String ownerUid;
  final List<String> imageUrls;
  final GeoPoint? approximateLocation;
  String status;

  Offer({
    required this.id,
    required this.name,
    required this.merchant,
    required this.category,
    required this.units,
    required this.allergens,
    required this.storage,
    required this.address,
    required this.kg,
    required this.price,
    required this.original,
    required this.status,
    required this.categoryCode,
    required this.ownerUid,
    this.imageUrls = const [],
    this.approximateLocation,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'merchant': merchant,
    'category': category,
    'units': units,
    'allergens': allergens,
    'storage': storage,
    'address': address,
    'kg': kg,
    'price': price,
    'original': original,
    'status': status,
    'categoryCode': categoryCode,
    'ownerUid': ownerUid,
    'imageUrls': imageUrls,
    if (approximateLocation != null) 'approximateLocation': approximateLocation,
  };

  factory Offer.fromJson(Map<String, dynamic> json) => Offer(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    merchant: json['merchant'] as String? ?? '',
    category: json['category'] as String? ?? '',
    units: json['units'] as String? ?? '',
    allergens: json['allergens'] as String? ?? '',
    storage: json['storage'] as String? ?? '',
    address: json['address'] as String? ?? '',
    kg: (json['kg'] as num? ?? 0).toDouble(),
    price: (json['price'] as num? ?? 0).toDouble(),
    original: (json['original'] as num? ?? 0).toDouble(),
    status: json['status'] as String? ?? '',
    categoryCode: json['categoryCode'] as int? ?? 0,
    ownerUid: json['ownerUid'] as String? ?? '',
    imageUrls: const [],
    approximateLocation: json['approximateLocation'] as GeoPoint?,
  );
}

Map<String, dynamic> _newChatData({
  required Offer offer,
  required String buyerUid,
  required String sellerUid,
  required String buyerName,
  required String sellerName,
}) => {
  'offerId': offer.id,
  'offerName': offer.name,
  'offerImageUrl': offer.imageUrls.firstOrNull ?? '',
  'buyerUid': buyerUid,
  'sellerUid': sellerUid,
  'buyerName': buyerName,
  'sellerName': sellerName,
  'participantUids': [buyerUid, sellerUid],
  'lastMessage': '',
  'lastMessageBy': '',
  'lastMessageId': '',
  'createdAt': FieldValue.serverTimestamp(),
  'updatedAt': FieldValue.serverTimestamp(),
};

class Operation {
  final String id, offerId, code, kind;
  final String requesterUid, publisherUid;
  final double price;
  String status;

  Operation({
    required this.id,
    required this.offerId,
    required this.code,
    required this.kind,
    required this.price,
    required this.status,
    required this.requesterUid,
    required this.publisherUid,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'offerId': offerId,
    'code': code,
    'kind': kind,
    'price': price,
    'status': status,
    'requesterUid': requesterUid,
    'publisherUid': publisherUid,
  };

  factory Operation.fromJson(Map<String, dynamic> json) => Operation(
    id: json['id'],
    offerId: json['offerId'],
    code: json['code'],
    kind: json['kind'],
    price: (json['price'] as num).toDouble(),
    status: json['status'],
    requesterUid: json['requesterUid'] ?? '',
    publisherUid: json['publisherUid'] ?? '',
  );
}

class Report {
  final String id, offerId, reason, evidence;
  String status;
  String resolution;

  Report({
    required this.id,
    required this.offerId,
    required this.reason,
    required this.evidence,
    this.status = 'pending',
    this.resolution = '',
  });

  factory Report.fromJson(Map<String, dynamic> json, String id) => Report(
    id: id,
    offerId: json['offerId'] as String? ?? '',
    reason: json['reason'] as String? ?? '',
    evidence: json['evidence'] as String? ?? '',
    status: json['status'] as String? ?? 'pending',
    resolution: json['resolution'] as String? ?? '',
  );
}

class AgapeApp extends StatelessWidget {
  const AgapeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ágape',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: green),
        scaffoldBackgroundColor: cream,
      ),
      home: const AppShell(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.onCredentialsLogin,
    required this.onPasswordReset,
  });
  final Future<void> Function(String email, String password) onCredentialsLogin;
  final Future<void> Function(String email) onPasswordReset;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loggingIn = false;

  void _openRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegistrationPage(
          onRegistered: (user) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => EmailVerificationPage(
                  user: user,
                  onVerified: () => Navigator.of(context).pop(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final form = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mobilePreview) ...[
                Center(child: Image.asset('assets/agape.png', height: 96)),
                const SizedBox(height: 10),
              ],
              const Text(
                'BIENVENIDO A ÁGAPE',
                style: TextStyle(
                  color: Color(0xFF61806C),
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                !mobilePreview
                    ? 'Qué gusto verte por aquí'
                    : 'Alimentos que conectan',
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.15,
                  color: green,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                !mobilePreview
                    ? 'Acceso para administradores y moderadores.'
                    : 'Inicia sesión para continuar.',
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña',
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _loggingIn
                      ? null
                      : () async {
                          if (_email.text.trim().isEmpty ||
                              _password.text.isEmpty) {
                            return;
                          }
                          setState(() => _loggingIn = true);
                          try {
                            await widget.onCredentialsLogin(
                              _email.text,
                              _password.text,
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _loggingIn = false);
                            }
                          }
                        },
                  child: _loggingIn
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Iniciar sesión'),
                ),
              ),
              TextButton(
                onPressed: () async {
                  if (_email.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Escribe tu correo para recuperarlo.'),
                      ),
                    );
                    return;
                  }
                  await widget.onPasswordReset(_email.text);
                },
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
              if (mobilePreview) ...[
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _openRegistration,
                    child: const Text('Crear una cuenta'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (mobilePreview) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(child: form),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 900) {
            return SafeArea(child: form);
          }

          final leftWidth = constraints.maxWidth * 0.5;
          final fontSize = leftWidth < 500 ? 32.0 : 42.0;
          return Row(
            children: [
              Expanded(
                child: Container(
                  color: const Color(0xFFEAF0DD),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 40,
                    vertical: 40,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Image.asset('assets/agape.png', height: 65),
                          const SizedBox(width: 8),
                          const Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ágape',
                                  style: TextStyle(
                                    color: green,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Alimentos que conectan',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      const Text(
                        'UN PEQUEÑO GESTO,\nUNA GRAN DIFERENCIA',
                        style: TextStyle(
                          color: Color(0xFF61806C),
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Menos desperdicio.\nMás oportunidades\npara compartir.',
                        style: TextStyle(
                          color: green,
                          height: 1.12,
                          fontSize: fontSize,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        'Veracruz, México',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: form),
            ],
          );
        },
      ),
    );
  }
}

class _AdminDashboard extends StatelessWidget {
  const _AdminDashboard({required this.offers, required this.operations});
  final List<Offer> offers;
  final List<Operation> operations;

  @override
  Widget build(BuildContext context) {
    final delivered = operations
        .where((operation) => operation.status == 'delivered')
        .toList();
    final kg = delivered.fold<double>(
      0,
      (total, operation) =>
          total +
          (offers
                  .where((offer) => offer.id == operation.offerId)
                  .firstOrNull
                  ?.kg ??
              0),
    );
    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text(
          'Resumen general',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _StatCard(Icons.fastfood, '${offers.length}', 'Publicaciones'),
            _StatCard(Icons.receipt_long, '${operations.length}', 'Retiros'),
            _StatCard(Icons.check_circle, '${delivered.length}', 'Entregas'),
            _StatCard(
              Icons.eco,
              '${kg.toStringAsFixed(1)} kg',
              'Kg reportados en entregas',
            ),
          ],
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.icon, this.value, this.label);
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: lime,
              foregroundColor: green,
              child: Icon(icon),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(label, style: const TextStyle(color: Colors.grey)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _OffersAdminPage extends StatelessWidget {
  const _OffersAdminPage({required this.offers});
  final List<Offer> offers;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      Text(
        'Publicaciones',
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(color: green, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Oferta')),
              DataColumn(label: Text('Comercio')),
              DataColumn(label: Text('Categoría')),
              DataColumn(label: Text('Estado')),
              DataColumn(label: Text('Peso')),
            ],
            rows: offers
                .map(
                  (offer) => DataRow(
                    cells: [
                      DataCell(Text(offer.name)),
                      DataCell(Text(offer.merchant)),
                      DataCell(Text(offer.category)),
                      DataCell(Text(offer.status)),
                      DataCell(
                        Text(
                          offer.kg > 0 ? '${offer.kg} kg' : 'No especificado',
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          ),
        ),
      ),
    ],
  );
}

class _ReportPage extends StatefulWidget {
  const _ReportPage({
    required this.reports,
    required this.offers,
    required this.onResolve,
  });
  final List<Report> reports;
  final List<Offer> offers;
  final Future<void> Function(Report report, bool blockOffer, String resolution)
  onResolve;

  @override
  State<_ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<_ReportPage> {
  Future<void> _resolve(Report report) async {
    final controller = TextEditingController();
    var blockOffer = false;
    final result = await showDialog<(bool, String)>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Resolver reporte'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivo de la resolución',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: blockOffer,
                onChanged: (value) =>
                    setDialogState(() => blockOffer = value ?? false),
                title: const Text('Bloquear la publicación'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (blockOffer, controller.text.trim())),
              child: const Text('Resolver'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null) return;
    try {
      await widget.onResolve(report, result.$1, result.$2);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo resolver el reporte.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reports.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Text(
            'Reportes y moderación',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: green, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'No hay reportes pendientes.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text(
          'Reportes y moderación',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        ...widget.reports.map(
          (report) => Card(
            child: ListTile(
              title: Text(report.reason),
              subtitle: Text(report.evidence),
              trailing: FilledButton(
                onPressed: report.status == 'pending'
                    ? () => _resolve(report)
                    : null,
                child: Text(
                  report.status == 'pending' ? 'Resolver' : 'Resuelto',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _IndicatorsPage extends StatelessWidget {
  const _IndicatorsPage({required this.offers, required this.operations});
  final List<Offer> offers;
  final List<Operation> operations;

  @override
  Widget build(BuildContext context) {
    final delivered = operations
        .where((operation) => operation.status == 'delivered')
        .toList();
    final kg = delivered.fold<double>(
      0,
      (total, operation) =>
          total +
          (offers
                  .where((offer) => offer.id == operation.offerId)
                  .firstOrNull
                  ?.kg ??
              0),
    );
    final sale = delivered
        .where((operation) => operation.kind == 'sale')
        .length;
    final donation = delivered
        .where((operation) => operation.kind != 'sale')
        .length;
    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text(
          'El impacto de compartir',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _StatCard(
              Icons.eco_outlined,
              '${kg.toStringAsFixed(1)} kg',
              'Kg reportados',
            ),
            _StatCard(
              Icons.shopping_bag_outlined,
              '$sale',
              'Lotes vendidos y entregados',
            ),
            _StatCard(
              Icons.favorite_outline,
              '$donation',
              'Lotes donados y entregados',
            ),
            _StatCard(
              Icons.local_shipping_outlined,
              '${operations.where((operation) => operation.status == 'pending').length}',
              'Retiros pendientes',
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Destino de los alimentos',
                  style: TextStyle(
                    color: green,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                _ImpactBar(
                  'Venta a precio reducido',
                  sale,
                  sale + donation,
                  green,
                ),
                _ImpactBar(
                  'Donación entregada',
                  donation,
                  sale + donation,
                  orange,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImpactBar extends StatelessWidget {
  const _ImpactBar(this.label, this.value, this.total, this.color);
  final String label;
  final int value;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label · $value lote(s)', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: total == 0 ? 0 : value / total,
          minHeight: 10,
          color: color,
          backgroundColor: const Color(0xFFF0F4E9),
          borderRadius: BorderRadius.circular(8),
        ),
      ],
    ),
  );
}

class _TracePage extends StatelessWidget {
  const _TracePage({required this.operations, required this.offers});
  final List<Operation> operations;
  final List<Offer> offers;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      Text(
        'Trazabilidad',
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(color: green, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      Card(
        child: operations.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'Aún no hay movimientos registrados.',
                  textAlign: TextAlign.center,
                ),
              )
            : Column(
                children: operations.map((operation) {
                  final offer = offers
                      .where((item) => item.id == operation.offerId)
                      .firstOrNull;
                  return ListTile(
                    leading: const Icon(
                      Icons.check_circle_outline,
                      color: green,
                    ),
                    title: Text(offer?.name ?? operation.offerId),
                    subtitle: Text('${operation.id} · ${operation.status}'),
                  );
                }).toList(),
              ),
      ),
    ],
  );
}

class MobileShell extends StatelessWidget {
  const MobileShell({
    super.key,
    required this.role,
    required this.tab,
    required this.offers,
    required this.operations,
    required this.onTab,
    required this.onReserve,
    required this.onDeliver,
    required this.onAddPublication,
    required this.onAddReport,
    required this.onClosePublication,
    required this.onStartChat,
    required this.onLogout,
    this.readOnlyPreview = false,
    this.onExitPreview,
    this.onPreviewRoleChanged,
  });

  final UserRole role;
  final int tab;
  final List<Offer> offers;
  final List<Operation> operations;
  final ValueChanged<int> onTab;
  final Future<void> Function(Offer) onReserve;
  final Future<void> Function(Operation, String) onDeliver;
  final Future<void> Function({
    required String name,
    required String category,
    required String units,
    required String allergens,
    required String storage,
    required String address,
    required double kg,
    required double price,
    required double original,
    required String status,
    required List<String> imageUrls,
    required GeoPoint? approximateLocation,
  })
  onAddPublication;
  final Future<void> Function({
    required String offerId,
    required String reason,
    required String evidence,
  })
  onAddReport;
  final Future<void> Function(Offer) onClosePublication;
  final Future<void> Function(Offer) onStartChat;
  final VoidCallback onLogout;
  final bool readOnlyPreview;
  final VoidCallback? onExitPreview;
  final ValueChanged<UserRole>? onPreviewRoleChanged;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[];
    final destinations = <NavigationDestination>[];
    final ownOffers = offers
        .where(
          (offer) => offer.ownerUid == FirebaseAuth.instance.currentUser?.uid,
        )
        .toList();

    if (role == UserRole.usuario) {
      pages.addAll([
        CatalogPage(
          offers: offers,
          onReserve: onReserve,
          onReport: onAddReport,
          onStartChat: onStartChat,
          readOnlyPreview: readOnlyPreview,
        ),
        CommercePublicationsPage(
          role: role,
          offers: ownOffers,
          onAdd: onAddPublication,
          onClosePublication: onClosePublication,
          readOnlyPreview: readOnlyPreview,
        ),
        WithdrawalsPage(
          role: role,
          operations: operations,
          offers: offers,
          onDeliver: onDeliver,
          readOnlyPreview: readOnlyPreview,
        ),
        _ChatInboxPage(onDeliver: onDeliver, readOnlyPreview: readOnlyPreview),
        ProfilePage(
          onLogout: onLogout,
          roleLabel: 'Usuario',
          readOnlyPreview: readOnlyPreview,
          previewRoleLabel: readOnlyPreview ? 'Usuario' : null,
        ),
      ]);
      destinations.addAll(const [
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          label: 'Explorar',
        ),
        NavigationDestination(
          icon: Icon(Icons.add_circle_outline),
          label: 'Publicar donación',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          label: 'Mis retiros',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          label: 'Chats',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Perfil',
        ),
      ]);
    } else if (role == UserRole.comercio) {
      pages.addAll([
        RoleDashboardPage(
          role: role,
          offers: ownOffers,
          operations: operations,
        ),
        CommercePublicationsPage(
          role: role,
          offers: ownOffers,
          onAdd: onAddPublication,
          onClosePublication: onClosePublication,
          readOnlyPreview: readOnlyPreview,
        ),
        WithdrawalsPage(
          role: role,
          operations: operations,
          offers: offers,
          onDeliver: onDeliver,
          readOnlyPreview: readOnlyPreview,
        ),
        _ChatInboxPage(onDeliver: onDeliver, readOnlyPreview: readOnlyPreview),
        ProfilePage(
          onLogout: onLogout,
          roleLabel: 'Comercio',
          readOnlyPreview: readOnlyPreview,
          previewRoleLabel: readOnlyPreview ? 'Restaurante' : null,
        ),
      ]);
      destinations.addAll(const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          label: 'Mi panel',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          label: 'Publicaciones',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          label: 'Entregas',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          label: 'Chats',
        ),
        NavigationDestination(
          icon: Icon(Icons.store_outlined),
          label: 'Establecimiento',
        ),
      ]);
    } else {
      pages.addAll([
        RoleDashboardPage(role: role, offers: offers, operations: operations),
        CatalogPage(
          offers: offers,
          onReserve: onReserve,
          onReport: onAddReport,
          onStartChat: onStartChat,
          readOnlyPreview: readOnlyPreview,
        ),
        CommercePublicationsPage(
          role: role,
          offers: ownOffers,
          onAdd: onAddPublication,
          onClosePublication: onClosePublication,
          readOnlyPreview: readOnlyPreview,
        ),
        WithdrawalsPage(
          role: role,
          operations: operations,
          offers: offers,
          onDeliver: onDeliver,
          readOnlyPreview: readOnlyPreview,
        ),
        _ChatInboxPage(onDeliver: onDeliver, readOnlyPreview: readOnlyPreview),
        ProfilePage(
          onLogout: onLogout,
          roleLabel: 'Banco de alimentos',
          readOnlyPreview: readOnlyPreview,
          previewRoleLabel: readOnlyPreview ? 'Banco de alimentos' : null,
        ),
      ]);
      destinations.addAll(const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          label: 'Mi panel',
        ),
        NavigationDestination(
          icon: Icon(Icons.favorite_outline),
          label: 'Donaciones',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          label: 'Publicaciones',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          label: 'Retiros',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          label: 'Chats',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Perfil',
        ),
      ]);
    }
    final safeIndex = tab >= pages.length ? 0 : tab;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Row(
          children: [
            Image.asset('assets/agape.png', height: 42),
            const SizedBox(width: 6),
            const Text('Ágape', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          if (readOnlyPreview) ...[
            PopupMenuButton<UserRole>(
              tooltip: 'Cambiar rol de vista previa',
              icon: const Icon(Icons.swap_horiz),
              onSelected: onPreviewRoleChanged,
              itemBuilder: (context) => const [
                PopupMenuItem(value: UserRole.usuario, child: Text('Usuario')),
                PopupMenuItem(
                  value: UserRole.comercio,
                  child: Text('Restaurante'),
                ),
                PopupMenuItem(
                  value: UserRole.banco,
                  child: Text('Banco de alimentos'),
                ),
              ],
            ),
            IconButton(
              tooltip: 'Salir de la vista previa',
              onPressed: onExitPreview,
              icon: const Icon(Icons.close),
            ),
          ] else
            const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          if (readOnlyPreview)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFFFF3E0),
              child: Row(
                children: [
                  const Icon(Icons.visibility_outlined, color: green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Vista previa de ${_previewRoleName(role)} · '
                      'Solo lectura; no se guardan cambios.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: pages[safeIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: onTab,
        destinations: destinations,
      ),
    );
  }

  String _previewRoleName(UserRole role) => switch (role) {
    UserRole.usuario => 'Usuario',
    UserRole.comercio => 'Restaurante',
    UserRole.banco => 'Banco de alimentos',
    UserRole.admin => 'Administrador',
    UserRole.moderador => 'Moderador',
  };
}

class RoleDashboardPage extends StatelessWidget {
  const RoleDashboardPage({
    super.key,
    required this.role,
    required this.offers,
    required this.operations,
  });

  final UserRole role;
  final List<Offer> offers;
  final List<Operation> operations;

  @override
  Widget build(BuildContext context) {
    final commerce = role == UserRole.comercio;
    final pending = operations
        .where((operation) => operation.status == 'pending')
        .length;
    final delivered = operations
        .where((operation) => operation.status == 'delivered')
        .length;
    final deliveredOfferIds = operations
        .where((operation) => operation.status == 'delivered')
        .map((operation) => operation.offerId)
        .toSet();
    final kg = offers
        .where((offer) => deliveredOfferIds.contains(offer.id))
        .fold<double>(0, (total, offer) => total + offer.kg);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          commerce
              ? 'Tu comercio también hace la diferencia'
              : 'Conectamos alimentos con oportunidades',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: green,
            height: 1.15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          height: 180,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF0DD),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                commerce
                    ? 'Lo que te sobra,\na alguien le hace falta.'
                    : 'Cada recolección\nacerca un nuevo comienzo.',
                style: const TextStyle(
                  color: green,
                  fontSize: 24,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                commerce
                    ? 'Publica excedentes seguros y acompaña su entrega.'
                    : 'Organiza retiros y registra donativos.',
                style: const TextStyle(color: Color(0xFF6C7D62)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MobileStat(
              pending.toString(),
              commerce ? 'Retiros pendientes' : 'Recolecciones',
              Icons.local_shipping_outlined,
            ),
            _MobileStat(
              delivered.toString(),
              'Entregas completadas',
              Icons.check_circle_outline,
            ),
            _MobileStat(
              kg.toStringAsFixed(1),
              'Kg reportados',
              Icons.eco_outlined,
            ),
          ],
        ),
      ],
    );
  }
}

class _MobileStat extends StatelessWidget {
  const _MobileStat(this.value, this.label, this.icon);
  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 155,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: green),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                color: green,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class CommercePublicationsPage extends StatelessWidget {
  const CommercePublicationsPage({
    super.key,
    required this.role,
    required this.offers,
    required this.onAdd,
    required this.onClosePublication,
    this.readOnlyPreview = false,
  });

  final UserRole role;
  final List<Offer> offers;
  final Future<void> Function({
    required String name,
    required String category,
    required String units,
    required String allergens,
    required String storage,
    required String address,
    required double kg,
    required double price,
    required double original,
    required String status,
    required List<String> imageUrls,
    required GeoPoint? approximateLocation,
  })
  onAdd;
  final Future<void> Function(Offer) onClosePublication;
  final bool readOnlyPreview;

  Future<void> _publish(BuildContext context) async {
    final pageContext = context;
    final name = TextEditingController();
    final units = TextEditingController();
    final allergens = TextEditingController();
    final storage = TextEditingController();
    final address = TextEditingController();
    final kg = TextEditingController();
    final price = TextEditingController();
    final original = TextEditingController();
    var category = 'Panadería';
    var status = role == UserRole.usuario || role == UserRole.banco
        ? 'donation'
        : 'sale';
    GeoPoint? approximateLocation;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Publicar alimento',
                  style: TextStyle(
                    fontSize: 20,
                    color: green,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del producto',
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items:
                      const [
                            'Panadería',
                            'Frutas y verduras',
                            'Comida preparada',
                            'Lácteos',
                          ]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                  onChanged: (value) =>
                      setSheetState(() => category = value ?? category),
                  decoration: const InputDecoration(labelText: 'Categoría'),
                ),
                TextField(
                  controller: units,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad y presentación',
                  ),
                ),
                TextField(
                  controller: allergens,
                  decoration: const InputDecoration(
                    labelText: 'Alérgenos o contaminación cruzada',
                  ),
                ),
                TextField(
                  controller: storage,
                  decoration: const InputDecoration(
                    labelText: 'Conservación y manejo',
                  ),
                ),
                TextField(
                  controller: address,
                  decoration: const InputDecoration(
                    labelText: 'Dirección para recoger',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final selectedLocation = await showDialog<LatLng>(
                      context: context,
                      builder: (_) => _ApproximateLocationPicker(
                        initialLocation: approximateLocation,
                      ),
                    );
                    if (selectedLocation != null) {
                      setSheetState(
                        () => approximateLocation = GeoPoint(
                          _roundCoordinate(selectedLocation.latitude),
                          _roundCoordinate(selectedLocation.longitude),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    approximateLocation == null
                        ? 'Elegir ubicación aproximada (opcional)'
                        : 'Ubicación aproximada seleccionada',
                  ),
                ),
                const Text(
                  'Se guarda redondeada para mostrar solo una zona cercana, '
                  'no tu punto exacto.',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: kg,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    TextInputFormatter.withFunction(
                      (oldValue, newValue) =>
                          RegExp(r'^\d*\.?\d*$').hasMatch(newValue.text)
                          ? newValue
                          : oldValue,
                    ),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Peso aproximado (kg, opcional)',
                    suffixIcon: Tooltip(
                      message:
                          'Opcional. Si lo ingresas, usa solo números; '
                          'puedes escribir decimales con punto.',
                      child: Icon(Icons.info_outline),
                    ),
                  ),
                ),
                if (role != UserRole.usuario && role != UserRole.banco)
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    items: const [
                      DropdownMenuItem(
                        value: 'sale',
                        child: Text('Venta a precio reducido'),
                      ),
                      DropdownMenuItem(
                        value: 'donation',
                        child: Text('Donación gratuita'),
                      ),
                    ],
                    onChanged: (value) =>
                        setSheetState(() => status = value ?? status),
                    decoration: const InputDecoration(
                      labelText: 'Publicar como',
                    ),
                  ),
                if (status == 'sale') ...[
                  TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Precio reducido MXN',
                    ),
                  ),
                  TextField(
                    controller: original,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Precio original MXN',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final kgValue = kg.text.trim().isEmpty
                          ? 0.0
                          : double.tryParse(kg.text.trim());
                      final priceValue = status == 'sale'
                          ? double.tryParse(price.text)
                          : 0.0;
                      final originalValue = status == 'sale'
                          ? double.tryParse(original.text)
                          : 0.0;
                      if (name.text.trim().isEmpty ||
                          units.text.trim().isEmpty ||
                          allergens.text.trim().isEmpty ||
                          storage.text.trim().isEmpty ||
                          address.text.trim().isEmpty ||
                          kgValue == null ||
                          !kgValue.isFinite ||
                          kgValue < 0 ||
                          priceValue == null ||
                          originalValue == null ||
                          priceValue < 0 ||
                          originalValue < 0 ||
                          (status == 'sale' &&
                              (originalValue == 0 ||
                                  priceValue >= originalValue))) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Revisa los datos. El peso es opcional; '
                              'si lo ingresas, usa solo números.',
                            ),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(context);
                      try {
                        await onAdd(
                          name: name.text.trim(),
                          category: category,
                          units: units.text.trim(),
                          allergens: allergens.text.trim(),
                          storage: storage.text.trim(),
                          address: address.text.trim(),
                          kg: kgValue,
                          price: priceValue,
                          original: originalValue,
                          status: status,
                          imageUrls: const [],
                          approximateLocation: approximateLocation,
                        );
                        if (pageContext.mounted) {
                          ScaffoldMessenger.of(pageContext).showSnackBar(
                            const SnackBar(
                              content: Text('Publicación guardada.'),
                            ),
                          );
                        }
                      } catch (_) {
                        if (pageContext.mounted) {
                          ScaffoldMessenger.of(pageContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No se pudo guardar la publicación.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: const Text('Publicar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final controller in [
      name,
      units,
      allergens,
      storage,
      address,
      kg,
      price,
      original,
    ]) {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ownOffers = offers
        .where(
          (offer) => offer.ownerUid == FirebaseAuth.instance.currentUser?.uid,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Mis publicaciones',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: green, fontWeight: FontWeight.w800),
            ),
            if (!readOnlyPreview)
              FilledButton.icon(
                onPressed: () => _publish(context),
                icon: const Icon(Icons.add),
                label: Text(
                  role == UserRole.usuario ? 'Donar alimento' : 'Crear',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (ownOffers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'Todavía no tienes publicaciones.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ...ownOffers.map(
          (offer) => Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: lime,
                child: Icon(
                  offer.status == 'donation'
                      ? Icons.favorite
                      : Icons.bakery_dining,
                  color: green,
                ),
              ),
              title: Text(offer.name),
              subtitle: Text(
                '${offer.units} · ${offer.status == 'sale'
                    ? 'En venta'
                    : offer.status == 'donation'
                    ? 'Donación abierta'
                    : offer.status}',
              ),
              trailing:
                  ['sale', 'donation'].contains(offer.status) &&
                      !readOnlyPreview
                  ? TextButton(
                      onPressed: () async {
                        try {
                          await onClosePublication(offer);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'No se pudo cerrar la publicación.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: const Text('Cerrar'),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.offers,
    required this.onReserve,
    required this.onReport,
    required this.onStartChat,
    this.readOnlyPreview = false,
  });
  final List<Offer> offers;
  final Future<void> Function(Offer) onReserve;
  final Future<void> Function({
    required String offerId,
    required String reason,
    required String evidence,
  })
  onReport;
  final Future<void> Function(Offer) onStartChat;
  final bool readOnlyPreview;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String mode = 'todos';
  String search = '';
  String category = 'Todas';

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final filtered = widget.offers.where((offer) {
      final isAvailable = ['sale', 'donation'].contains(offer.status);
      final matchesMode =
          mode == 'todos' ||
          (mode == 'venta' && offer.status == 'sale') ||
          (mode == 'donacion' && offer.status == 'donation');
      final matchesSearch =
          search.isEmpty ||
          '${offer.name} ${offer.merchant}'.toLowerCase().contains(
            search.toLowerCase(),
          );
      final matchesCategory = category == 'Todas' || offer.category == category;
      return isAvailable &&
          offer.ownerUid != currentUid &&
          matchesMode &&
          matchesSearch &&
          matchesCategory;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Un buen día para rescatar',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        TextField(
          onChanged: (value) => setState(() => search = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Busca alimentos o comercios',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Todos'),
              selected: mode == 'todos',
              onSelected: (_) => setState(() => mode = 'todos'),
            ),
            ChoiceChip(
              label: const Text('Precio reducido'),
              selected: mode == 'venta',
              onSelected: (_) => setState(() => mode = 'venta'),
            ),
            ChoiceChip(
              label: const Text('Donaciones'),
              selected: mode == 'donacion',
              onSelected: (_) => setState(() => mode = 'donacion'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: category,
          items:
              const [
                    'Todas',
                    'Panadería',
                    'Frutas y verduras',
                    'Comida preparada',
                    'Lácteos',
                  ]
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
          onChanged: (value) => setState(() => category = value ?? 'Todas'),
          decoration: const InputDecoration(
            labelText: 'Categoría',
            filled: true,
            fillColor: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No hay publicaciones disponibles con estos filtros.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ...filtered.map(
          (offer) => Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _showDetail(context, offer),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: lime,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: offer.imageUrls.isEmpty
                          ? Icon(
                              offer.categoryCode == 0
                                  ? Icons.bakery_dining
                                  : offer.categoryCode == 2
                                  ? Icons.restaurant
                                  : Icons.eco,
                              color: green,
                              size: 36,
                            )
                          : Image.network(
                              offer.imageUrls.first,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.broken_image_outlined,
                                color: green,
                              ),
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            offer.merchant,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            offer.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            offer.units,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            offer.status == 'donation'
                                ? 'Donación abierta'
                                : '\$${offer.price.toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: green,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showDetail(BuildContext context, Offer offer) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _OfferDetailPage(
          offer: offer,
          readOnlyPreview: widget.readOnlyPreview,
          onReserve: () => widget.onReserve(offer),
          onStartChat: () => widget.onStartChat(offer),
          onReport: () => _report(context, offer),
        ),
      ),
    );
  }

  Future<void> _report(BuildContext context, Offer offer) async {
    final evidence = TextEditingController();
    var reason = 'Información incorrecta';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Reportar publicación'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: reason,
                items:
                    const [
                          'Información incorrecta',
                          'Alimento en mal estado',
                          'Ubicación incorrecta',
                          'Otro',
                        ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                onChanged: (value) =>
                    setDialogState(() => reason = value ?? reason),
              ),
              TextField(
                controller: evidence,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Detalles del reporte',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Enviar'),
            ),
          ],
        ),
      ),
    );
    if (submitted != true) {
      evidence.dispose();
      return;
    }

    try {
      await widget.onReport(
        offerId: offer.id,
        reason: reason,
        evidence: evidence.text.trim(),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reporte enviado a moderación.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo enviar el reporte.')),
        );
      }
    } finally {
      evidence.dispose();
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 2),
        Text(value),
      ],
    ),
  );
}

class _OfferDetailPage extends StatelessWidget {
  const _OfferDetailPage({
    required this.offer,
    required this.readOnlyPreview,
    required this.onReserve,
    required this.onStartChat,
    required this.onReport,
  });

  final Offer offer;
  final bool readOnlyPreview;
  final Future<void> Function() onReserve;
  final Future<void> Function() onStartChat;
  final Future<void> Function() onReport;

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    try {
      await action();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'No se pudo completar.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo completar: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(offer.name),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
    ),
    body: LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 6,
                  child: _OfferImageGallery(imageUrls: offer.imageUrls),
                ),
                const SizedBox(width: 28),
                Expanded(flex: 5, child: _details(context, isWide: true)),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SizedBox(
              height: min(constraints.maxHeight * 0.42, 380),
              child: _OfferImageGallery(imageUrls: offer.imageUrls),
            ),
            const SizedBox(height: 18),
            _details(context, isWide: false),
          ],
        );
      },
    ),
  );

  Widget _details(BuildContext context, {required bool isWide}) {
    final canInteract =
        !readOnlyPreview &&
        ['sale', 'donation'].contains(offer.status) &&
        offer.ownerUid != FirebaseAuth.instance.currentUser?.uid;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          offer.name,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          offer.merchant,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: Colors.black54),
        ),
        const SizedBox(height: 14),
        Chip(
          avatar: Icon(
            offer.status == 'donation'
                ? Icons.volunteer_activism_outlined
                : Icons.sell_outlined,
            color: green,
          ),
          label: Text(
            offer.status == 'donation'
                ? 'Donación gratuita'
                : offer.status == 'sale'
                ? 'Precio reducido'
                : offer.status,
          ),
          backgroundColor: lime,
        ),
        if (offer.status == 'sale') ...[
          const SizedBox(height: 4),
          Text(
            '\$${offer.price.toStringAsFixed(2)} MXN',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: green, fontWeight: FontWeight.w800),
          ),
        ],
        const Divider(height: 28),
        _DetailRow('Cantidad', offer.units),
        _DetailRow(
          'Peso aproximado',
          offer.kg > 0 ? '${offer.kg} kg' : 'No especificado',
        ),
        _DetailRow('Categoría', offer.category),
        _DetailRow('Alérgenos', offer.allergens),
        _DetailRow('Conservación', offer.storage),
        _DetailRow('Punto de retiro', offer.address),
        const SizedBox(height: 10),
        Text(
          'Zona aproximada del publicador',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        _ApproximateLocationMap(location: offer.approximateLocation),
        if (readOnlyPreview) ...[
          const SizedBox(height: 16),
          const Text(
            'Vista previa: las acciones están deshabilitadas.',
            style: TextStyle(color: Colors.black54),
          ),
        ],
        const SizedBox(height: 18),
        if (canInteract) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _runAction(
                context,
                onReserve,
                successMessage: 'Retiro reservado.',
              ),
              icon: const Icon(Icons.volunteer_activism_outlined),
              label: Text(
                offer.status == 'donation'
                    ? 'Reclamar donación'
                    : 'Reservar por \$${offer.price.toStringAsFixed(2)}',
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _runAction(
                context,
                onStartChat,
                successMessage: 'Abriendo conversación…',
              ),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Contactar al publicador'),
            ),
          ),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: () => _runAction(
                context,
                onReport,
                successMessage: 'Reporte enviado a moderación.',
              ),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Reportar publicación'),
            ),
          ),
        ] else if (offer.ownerUid ==
            FirebaseAuth.instance.currentUser?.uid) ...[
          const Text('Esta es tu propia publicación.'),
        ],
      ],
    );

    if (!isWide) return content;
    return SingleChildScrollView(child: content);
  }
}

class _OfferImageGallery extends StatefulWidget {
  const _OfferImageGallery({required this.imageUrls});

  final List<String> imageUrls;

  @override
  State<_OfferImageGallery> createState() => _OfferImageGalleryState();
}

class _OfferImageGalleryState extends State<_OfferImageGallery> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final urls = widget.imageUrls;
    if (urls.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: lime,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.image_outlined, size: 72, color: green),
              SizedBox(height: 8),
              Text('El publicador no añadió imágenes'),
            ],
          ),
        ),
      );
    }

    final selected = _selectedIndex.clamp(0, urls.length - 1);
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox.expand(
              child: Image.network(
                urls[selected],
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image_outlined, size: 64),
                      SizedBox(height: 8),
                      Text('No se pudo cargar esta imagen.'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (urls.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: urls.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => InkWell(
                onTap: () => setState(() => _selectedIndex = index),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 82,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selected == index ? green : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.network(
                    urls[index],
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ApproximateLocationPicker extends StatefulWidget {
  const _ApproximateLocationPicker({this.initialLocation});

  final GeoPoint? initialLocation;

  @override
  State<_ApproximateLocationPicker> createState() =>
      _ApproximateLocationPickerState();
}

class _ApproximateLocationPickerState
    extends State<_ApproximateLocationPicker> {
  final _mapController = MapController();
  LatLng? _selectedLocation;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocation;
    if (initial != null) {
      _selectedLocation = LatLng(initial.latitude, initial.longitude);
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _useDeviceLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Activa la ubicación del dispositivo para continuar.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('No se concedió permiso para usar la ubicación.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
        ),
      );
      final approximate = LatLng(
        _roundCoordinate(position.latitude),
        _roundCoordinate(position.longitude),
      );
      if (!mounted) return;
      setState(() => _selectedLocation = approximate);
      _mapController.move(approximate, 13);
    } on Exception catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final initialCenter = _selectedLocation ?? const LatLng(19.4326, -99.1332);
    return Dialog(
      child: SizedBox(
        width: min(size.width - 40, 760),
        height: min(size.height - 60, 700),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ubicación aproximada',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'La ubicación se redondeará antes de guardarse. Toca el mapa '
                'para ajustar el punto aproximado.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _locating ? null : _useDeviceLocation,
                  icon: _locating
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                  label: const Text('Centrar en mi ubicación'),
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: initialCenter,
                      initialZoom: 12,
                      onTap: (_, point) {
                        setState(
                          () => _selectedLocation = LatLng(
                            _roundCoordinate(point.latitude),
                            _roundCoordinate(point.longitude),
                          ),
                        );
                      },
                    ),
                    children: [
                      _openStreetMapTileLayer,
                      if (_selectedLocation case final location?)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: location,
                              width: 44,
                              height: 48,
                              child: const Icon(
                                Icons.location_pin,
                                color: Colors.red,
                                size: 44,
                              ),
                            ),
                          ],
                        ),
                      _openStreetMapAttribution,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _selectedLocation == null
                        ? null
                        : () => Navigator.pop(context, _selectedLocation),
                    child: const Text('Usar esta zona'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final _openStreetMapTileLayer = TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'mx.agape.agape_flutter',
);

final _openStreetMapAttribution = RichAttributionWidget(
  attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
);

class _ApproximateLocationMap extends StatelessWidget {
  const _ApproximateLocationMap({required this.location});

  final GeoPoint? location;

  @override
  Widget build(BuildContext context) {
    final point = location;
    if (point == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(Icons.location_off_outlined, color: green),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'El publicador no compartió su ubicación aproximada.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final center = LatLng(point.latitude, point.longitude);
    return SizedBox(
      height: 280,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: FlutterMap(
          options: MapOptions(initialCenter: center, initialZoom: 14),
          children: [
            _openStreetMapTileLayer,
            MarkerLayer(
              markers: [
                Marker(
                  point: center,
                  width: 44,
                  height: 48,
                  child: const Icon(
                    Icons.location_pin,
                    color: Colors.red,
                    size: 44,
                  ),
                ),
              ],
            ),
            _openStreetMapAttribution,
          ],
        ),
      ),
    );
  }
}

class WithdrawalsPage extends StatelessWidget {
  const WithdrawalsPage({
    super.key,
    required this.role,
    required this.operations,
    required this.offers,
    required this.onDeliver,
    this.readOnlyPreview = false,
  });

  final UserRole role;
  final List<Operation> operations;
  final List<Offer> offers;
  final Future<void> Function(Operation, String) onDeliver;
  final bool readOnlyPreview;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Mis retiros',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: green, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        if (operations.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 48,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Aún no tienes reservas',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Explora alimentos y confirma tu primer rescate.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ...operations.map((operation) {
          final offer = offers
              .where((item) => item.id == operation.offerId)
              .firstOrNull;
          final isPublisher =
              (role == UserRole.comercio || role == UserRole.banco) &&
              operation.publisherUid == FirebaseAuth.instance.currentUser?.uid;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    offer?.name ?? 'Publicación no disponible',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${operation.id} · ${operation.kind == 'sale' ? 'Venta' : 'Donación'} · ${operation.status}',
                  ),
                  if (operation.status == 'pending') ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Código de retiro',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    if (!isPublisher)
                      Text(
                        operation.code,
                        style: const TextStyle(
                          color: green,
                          fontWeight: FontWeight.w900,
                          fontSize: 28,
                          letterSpacing: 5,
                        ),
                      ),
                    if (isPublisher) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: readOnlyPreview
                            ? null
                            : () => _confirmDelivery(context, operation),
                        child: const Text('Confirmar entrega'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _confirmDelivery(
    BuildContext context,
    Operation operation,
  ) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirmar entrega'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Código de seis dígitos',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || !context.mounted) return;
    try {
      await onDeliver(operation, code);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Entrega confirmada.')));
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'No se pudo confirmar.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo confirmar la entrega.')),
        );
      }
    }
  }
}

class _ChatInboxPage extends StatelessWidget {
  const _ChatInboxPage({required this.onDeliver, this.readOnlyPreview = false});

  final Future<void> Function(Operation, String) onDeliver;
  final bool readOnlyPreview;

  @override
  Widget build(BuildContext context) {
    if (readOnlyPreview) {
      return const Center(
        child: Text('Los mensajes no se muestran en la vista previa.'),
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Center(child: Text('Inicia sesión para ver tus chats.'));
    }

    final chats = FirebaseFirestore.instance
        .collection('chats')
        .where('participantUids', arrayContains: user.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: chats,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No se pudieron cargar los chats: ${snapshot.error}'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final conversations = snapshot.data!.docs.toList()
          ..sort((left, right) {
            final leftTime = left.data()['updatedAt'] as Timestamp?;
            final rightTime = right.data()['updatedAt'] as Timestamp?;
            return (rightTime?.millisecondsSinceEpoch ?? 0).compareTo(
              leftTime?.millisecondsSinceEpoch ?? 0,
            );
          });

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Mensajes',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: green, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (conversations.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Aún no tienes conversaciones. Puedes contactar al '
                    'publicador desde una publicación.',
                  ),
                ),
              ),
            ...conversations.map((chat) {
              final data = chat.data();
              final isBuyer = data['buyerUid'] == user.uid;
              final contactName = isBuyer
                  ? data['sellerName'] as String? ?? 'Publicador'
                  : data['buyerName'] as String? ?? 'Usuario';
              final lastMessage = data['lastMessage'] as String? ?? '';
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: lime,
                    foregroundColor: green,
                    child: const Icon(Icons.chat_bubble_outline),
                  ),
                  title: Text(contactName),
                  subtitle: Text(
                    '${data['offerName'] ?? 'Publicación'}'
                    '${lastMessage.isNotEmpty ? ' · $lastMessage' : ' · Iniciar conversación'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          _ChatPage(chatId: chat.id, onDeliver: onDeliver),
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _ChatPage extends StatefulWidget {
  const _ChatPage({required this.chatId, required this.onDeliver});

  final String chatId;
  final Future<void> Function(Operation, String) onDeliver;

  @override
  State<_ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<_ChatPage> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _confirmingDelivery = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final user = FirebaseAuth.instance.currentUser;
    final text = _messageController.text.trim();
    if (_sending || user == null || text.isEmpty || text.length > 2000) return;

    setState(() => _sending = true);
    final firestore = FirebaseFirestore.instance;
    final chatRef = firestore.collection('chats').doc(widget.chatId);
    final messageRef = chatRef.collection('messages').doc();
    try {
      await firestore.runTransaction((transaction) async {
        final chatSnapshot = await transaction.get(chatRef);
        final data = chatSnapshot.data();
        final participants = List<String>.from(
          data?['participantUids'] as List? ?? const [],
        );
        if (!chatSnapshot.exists || !participants.contains(user.uid)) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'No tienes acceso a esta conversación.',
          );
        }

        transaction.set(messageRef, {
          'senderUid': user.uid,
          'text': text,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.update(chatRef, {
          'lastMessage': text,
          'lastMessageBy': user.uid,
          'lastMessageId': messageRef.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      _messageController.clear();
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'No se pudo enviar.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmDelivery(Operation operation) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar entrega'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Código de 6 dígitos'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || code == null) return;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa el código completo de 6 dígitos.'),
        ),
      );
      return;
    }

    setState(() => _confirmingDelivery = true);
    try {
      await widget.onDeliver(operation, code);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Entrega confirmada. La publicación se cerró.'),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'No se pudo confirmar.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo confirmar la entrega: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _confirmingDelivery = false);
    }
  }

  Widget _donationDeliveryPanel(
    Map<String, dynamic> chatData,
    String? userUid,
  ) {
    final offerId = chatData['offerId'];
    if (userUid == null || offerId is! String || offerId.isEmpty) {
      return const SizedBox.shrink();
    }

    final firestore = FirebaseFirestore.instance;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: firestore.collection('offers').doc(offerId).snapshots(),
      builder: (context, offerSnapshot) {
        if (offerSnapshot.hasError) {
          return _deliveryPanelMessage(
            'No se pudo consultar el estado de la publicación.',
          );
        }
        final operationId =
            offerSnapshot.data?.data()?['operationId'] as String?;
        if (operationId == null || operationId.isEmpty) {
          return const SizedBox.shrink();
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: firestore
              .collection('operations')
              .doc(operationId)
              .snapshots(),
          builder: (context, operationSnapshot) {
            if (operationSnapshot.hasError) {
              return _deliveryPanelMessage(
                'No se pudo consultar el código de entrega.',
              );
            }
            final operationData = operationSnapshot.data?.data();
            if (operationData == null ||
                operationData['kind'] != 'donation' ||
                !['pending', 'delivered'].contains(operationData['status']) ||
                operationData['requesterUid'] != chatData['buyerUid'] ||
                operationData['publisherUid'] != chatData['sellerUid']) {
              return const SizedBox.shrink();
            }

            final isRequester = userUid == operationData['requesterUid'];
            final isPublisher = userUid == operationData['publisherUid'];
            if (!isRequester && !isPublisher) {
              return const SizedBox.shrink();
            }

            if (operationData['status'] == 'delivered') {
              return _deliveryPanelMessage(
                'Entrega confirmada. La publicación se cerró.',
                icon: Icons.check_circle_outline,
              );
            }

            if (isRequester) {
              return Card(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.key_outlined, color: green),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Código de entrega',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Compártelo con quien publicó al recibir la donación.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SelectableText(
                        operationData['code'] as String? ?? '',
                        style: const TextStyle(
                          color: green,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final operation = Operation.fromJson({
              ...operationData,
              'id': operationSnapshot.data!.id,
            });
            return Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: ListTile(
                leading: const Icon(Icons.verified_outlined, color: green),
                title: const Text('Confirma la entrega'),
                subtitle: const Text(
                  'Ingresa el código de 6 dígitos que te proporcione quien '
                  'reclamó la donación.',
                ),
                trailing: FilledButton(
                  onPressed: _confirmingDelivery
                      ? null
                      : () => _confirmDelivery(operation),
                  child: const Text('Verificar'),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _deliveryPanelMessage(String message, {IconData? icon}) => Card(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: ListTile(
      leading: Icon(icon ?? Icons.error_outline, color: green),
      title: Text(message),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final chatRef = FirebaseFirestore.instance
        .collection('chats')
        .doc(widget.chatId);
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: chatRef.snapshots(),
          builder: (context, snapshot) {
            final data = snapshot.data?.data();
            if (data == null || user == null) {
              return const Text('Conversación');
            }
            final peerName = data['buyerUid'] == user.uid
                ? data['sellerName'] as String? ?? 'Publicador'
                : data['buyerName'] as String? ?? 'Usuario';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(peerName),
                Text(
                  data['offerName'] as String? ?? 'Publicación',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: chatRef.snapshots(),
            builder: (context, snapshot) {
              final chatData = snapshot.data?.data();
              if (chatData == null) return const SizedBox.shrink();
              return _donationDeliveryPanel(chatData, user?.uid);
            },
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: chatRef
                  .collection('messages')
                  .orderBy('createdAt', descending: true)
                  .limit(100)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'No se pudo cargar la conversación: ${snapshot.error}',
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data!.docs;
                if (messages.isEmpty) {
                  return const Center(
                    child: Text(
                      'Envía un mensaje para iniciar la conversación.',
                    ),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final data = messages[index].data();
                    final isMine = data['senderUid'] == user?.uid;
                    return Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.72,
                        ),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isMine ? lime : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(data['text'] as String? ?? ''),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: const InputDecoration(
                        hintText: 'Escribe un mensaje',
                        counterText: '',
                        filled: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                    tooltip: 'Enviar mensaje',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.onLogout,
    this.roleLabel = 'Usuario',
    this.readOnlyPreview = false,
    this.previewRoleLabel,
  });

  final VoidCallback onLogout;
  final String roleLabel;
  final bool readOnlyPreview;
  final String? previewRoleLabel;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool loading = true;
  String fullName = '';
  String email = '';
  String role = '';
  String photoUrl = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        fullName = '';
        role = widget.roleLabel;
        loading = false;
      });
      return;
    }

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final data = snapshot.data();
    final storedName = (data?['fullName'] as String?)?.trim() ?? '';
    final authName = user.displayName?.trim() ?? '';
    final accountEmail = (data?['email'] as String?) ?? user.email ?? '';
    if (!mounted) return;
    setState(() {
      fullName = storedName.isNotEmpty
          ? storedName
          : authName.isNotEmpty
          ? authName
          : accountEmail;
      email = accountEmail;
      role =
          widget.previewRoleLabel ??
          switch (data?['role'] as String?) {
            'usuario' || 'cliente' => 'Usuario',
            'restaurante' => 'Restaurante',
            'banco' => 'Banco de alimentos',
            'moderador' => 'Moderador',
            'admin' => 'Administrador',
            _ => 'Usuario',
          };
      photoUrl = (data?['photoUrl'] as String?) ?? user.photoURL ?? '';
      loading = false;
    });
  }

  String get _initials {
    final words = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '';
    if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
    return '${words.first.substring(0, 1)}${words.last.substring(0, 1)}'
        .toUpperCase();
  }

  Future<void> _pickAndUploadPhoto() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 82,
    );
    if (image == null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final bytes = await image.readAsBytes();
      final reference = FirebaseStorage.instance
          .ref()
          .child('profile_photos')
          .child('${user.uid}.jpg');
      await reference.putData(
        bytes,
        SettableMetadata(contentType: image.mimeType ?? 'image/jpeg'),
      );
      final url = await reference.getDownloadURL();
      await AccountService().updatePhotoUrl(url);
      if (!mounted) return;
      setState(() => photoUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto de perfil actualizada.')),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message ?? 'No se pudo subir la fotografía.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo subir la fotografía.')),
      );
    }
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: fullName);
    final result = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Editar nombre'),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre completo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty) return;

    await AccountService().updateProfile(fullName: result);
    if (!mounted) return;
    setState(() => fullName = result);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Nombre actualizado.')));
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.readOnlyPreview)
          Card(
            color: const Color(0xFFFFF3E0),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'La interfaz está en vista previa. Los datos personales que '
                'aparecen aquí pertenecen a tu cuenta administrativa.',
              ),
            ),
          ),
        Stack(
          alignment: Alignment.bottomRight,
          clipBehavior: Clip.none,
          children: [
            Center(
              child: CircleAvatar(
                radius: 48,
                backgroundColor: lime,
                backgroundImage: photoUrl.isNotEmpty
                    ? NetworkImage(photoUrl)
                    : null,
                child: photoUrl.isEmpty
                    ? fullName.isEmpty
                          ? const Icon(Icons.person_outline, color: green)
                          : Text(
                              _initials,
                              style: const TextStyle(
                                color: green,
                                fontWeight: FontWeight.w900,
                                fontSize: 22,
                              ),
                            )
                    : null,
              ),
            ),
            if (!widget.readOnlyPreview)
              Positioned(
                right: MediaQuery.of(context).size.width / 2 - 66,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: green,
                  child: IconButton(
                    tooltip: 'Cambiar fotografía',
                    onPressed: _pickAndUploadPhoto,
                    icon: const Icon(
                      Icons.camera_alt_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          fullName,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(role, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          email,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 24),
        if (!widget.readOnlyPreview) ...[
          ListTile(
            tileColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: const Icon(Icons.edit_outlined, color: green),
            title: const Text('Editar nombre'),
            onTap: _editName,
          ),
          const SizedBox(height: 10),
          ListTile(
            tileColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Cerrar sesión'),
            onTap: widget.onLogout,
          ),
        ],
      ],
    );
  }
}

class _InstitutionalAccountsPage extends StatefulWidget {
  @override
  State<_InstitutionalAccountsPage> createState() =>
      _InstitutionalAccountsPageState();
}

class _InstitutionalAccountsPageState
    extends State<_InstitutionalAccountsPage> {
  final _pendingAccounts = FirebaseFirestore.instance
      .collection('users')
      .where('status', isEqualTo: 'pendiente_revision')
      .snapshots();
  String? _processingUid;

  Future<void> _approve(
    QueryDocumentSnapshot<Map<String, dynamic>> account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aprobar cuenta'),
        content: Text(
          '¿Confirmas la aprobación de ${_accountName(account.data())}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aprobar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _saveDecision(account, approved: true);
  }

  Future<void> _reject(
    QueryDocumentSnapshot<Map<String, dynamic>> account,
  ) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Rechazar cuenta'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Motivo del rechazo',
              hintText: 'Indica qué información debe corregirse.',
            ),
            onChanged: (_) => setDialogState(() {}),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: controller.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, controller.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              child: const Text('Rechazar'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (reason == null) return;
    await _saveDecision(account, approved: false, reason: reason);
  }

  Future<void> _saveDecision(
    QueryDocumentSnapshot<Map<String, dynamic>> account, {
    required bool approved,
    String reason = '',
  }) async {
    if (_processingUid != null) return;
    final actor = FirebaseAuth.instance.currentUser;
    if (actor == null) {
      _showMessage('Tu sesión expiró. Vuelve a iniciar sesión.');
      return;
    }

    setState(() => _processingUid = account.id);
    try {
      await account.reference.update({
        'status': approved ? 'activo' : 'rechazado',
        'reviewStatus': approved ? 'aprobado' : 'rechazado',
        'reviewedBy': actor.uid,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewReason': reason,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        _showMessage(approved ? 'Cuenta aprobada.' : 'Cuenta rechazada.');
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        _showMessage(error.message ?? 'No se pudo actualizar la solicitud.');
      }
    } finally {
      if (mounted) setState(() => _processingUid = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _accountName(Map<String, dynamic> data) {
    final profile = data['profile'] is Map
        ? Map<String, dynamic>.from(data['profile'] as Map)
        : <String, dynamic>{};
    final role = data['role'] as String?;
    final organization = role == 'restaurante'
        ? profile['businessName']
        : profile['institutionName'];
    return organization as String? ??
        data['fullName'] as String? ??
        data['email'] as String? ??
        'Cuenta institucional';
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _pendingAccounts,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No se pudieron cargar las solicitudes: ${snapshot.error}',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }

      final accounts = snapshot.data!.docs
          .where(
            (account) =>
                ['restaurante', 'banco'].contains(account.data()['role']),
          )
          .toList();

      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Text(
            'Cuentas institucionales',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: green, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Revisa la información antes de habilitar publicaciones y retiros.',
          ),
          const SizedBox(height: 20),
          if (accounts.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No hay solicitudes pendientes de revisión.'),
              ),
            )
          else
            ...accounts.map(
              (account) => _InstitutionalAccountCard(
                account: account,
                busy: _processingUid == account.id,
                onApprove: () => _approve(account),
                onReject: () => _reject(account),
              ),
            ),
        ],
      );
    },
  );
}

class _InstitutionalAccountCard extends StatelessWidget {
  const _InstitutionalAccountCard({
    required this.account,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> account;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final data = account.data();
    final profile = data['profile'] is Map
        ? Map<String, dynamic>.from(data['profile'] as Map)
        : <String, dynamic>{};
    final role = data['role'] as String?;
    final isRestaurant = role == 'restaurante';
    final name = isRestaurant
        ? profile['businessName'] as String? ?? 'Restaurante'
        : profile['institutionName'] as String? ?? 'Banco de alimentos';
    final verified = data['emailVerified'] == true;
    final details = <(String, String)>[
      ('Nombre legal', profile['legalName'] as String? ?? ''),
      ('RFC', profile['taxId'] as String? ?? ''),
      ('Responsable', profile['responsibleName'] as String? ?? ''),
      ('Cargo', profile['responsiblePosition'] as String? ?? ''),
      ('Teléfono', data['phone'] as String? ?? ''),
      ('Dirección', profile['address'] as String? ?? ''),
      ('Sitio o redes', profile['websiteOrSocialMedia'] as String? ?? ''),
      ('Documento sanitario', profile['sanitaryDocument'] as String? ?? ''),
    ].where((detail) => detail.$2.trim().isNotEmpty).toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: lime,
                  foregroundColor: green,
                  child: Icon(
                    isRestaurant ? Icons.restaurant_outlined : Icons.food_bank,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(data['email'] as String? ?? ''),
                      Text(
                        isRestaurant ? 'Restaurante' : 'Banco de alimentos',
                        style: const TextStyle(color: green),
                      ),
                    ],
                  ),
                ),
                Chip(
                  avatar: Icon(
                    verified
                        ? Icons.verified_outlined
                        : Icons.mark_email_unread_outlined,
                    size: 18,
                  ),
                  label: Text(
                    verified ? 'Correo verificado' : 'Correo sin verificar',
                  ),
                  backgroundColor: verified ? lime : const Color(0xFFFFF3E0),
                ),
              ],
            ),
            if (details.isNotEmpty) ...[
              const Divider(height: 28),
              Wrap(
                spacing: 28,
                runSpacing: 12,
                children: details
                    .map(
                      (detail) => SizedBox(
                        width: 280,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              detail.$1,
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                            SelectableText(detail.$2),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: busy ? null : onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                  child: const Text('Rechazar'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: busy || !verified ? null : onApprove,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: const Text('Aprobar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.role,
    required this.offers,
    required this.operations,
    required this.reports,
    required this.onResolveReport,
    required this.onLogout,
  });

  final UserRole role;
  final List<Offer> offers;
  final List<Operation> operations;
  final List<Report> reports;
  final Future<void> Function(Report report, bool blockOffer, String resolution)
  onResolveReport;
  final VoidCallback onLogout;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int selected = 0;
  UserRole? previewRole;
  int previewTab = 0;

  void _notifyPreviewReadOnly() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('La vista previa no permite realizar cambios.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (previewRole case final role?) {
      return MobileShell(
        role: role,
        tab: previewTab,
        offers: widget.offers,
        operations: const [],
        onTab: (value) => setState(() => previewTab = value),
        onReserve: (_) async => _notifyPreviewReadOnly(),
        onDeliver: (_, _) async => _notifyPreviewReadOnly(),
        onAddPublication: ({
          required String name,
          required String category,
          required String units,
          required String allergens,
          required String storage,
          required String address,
          required double kg,
          required double price,
          required double original,
          required String status,
          required List<String> imageUrls,
          required GeoPoint? approximateLocation,
        }) async => _notifyPreviewReadOnly(),
        onAddReport: ({
          required String offerId,
          required String reason,
          required String evidence,
        }) async => _notifyPreviewReadOnly(),
        onClosePublication: (_) async => _notifyPreviewReadOnly(),
        onStartChat: (_) async => _notifyPreviewReadOnly(),
        onLogout: _notifyPreviewReadOnly,
        readOnlyPreview: true,
        onExitPreview: () => setState(() {
          previewRole = null;
          previewTab = 0;
        }),
        onPreviewRoleChanged: (role) => setState(() {
          previewRole = role;
          previewTab = 0;
        }),
      );
    }

    final wide = MediaQuery.of(context).size.width >= 900;
    final items = widget.role == UserRole.moderador
        ? const [
            (Icons.flag_outlined, 'Reportes y moderación'),
            (Icons.inventory_2_outlined, 'Publicaciones'),
            (Icons.timeline_outlined, 'Trazabilidad'),
          ]
        : const [
            (Icons.grid_view_outlined, 'Resumen general'),
            (Icons.flag_outlined, 'Reportes y moderación'),
            (Icons.inventory_2_outlined, 'Publicaciones'),
            (Icons.timeline_outlined, 'Trazabilidad'),
            (Icons.bar_chart_outlined, 'Indicadores'),
            (Icons.approval_outlined, 'Cuentas institucionales'),
          ];

    final body = switch (selected) {
      1 =>
        widget.role == UserRole.moderador
            ? _OffersAdminPage(offers: widget.offers)
            : _ReportPage(
                reports: widget.reports,
                offers: widget.offers,
                onResolve: widget.onResolveReport,
              ),
      2 =>
        widget.role == UserRole.moderador
            ? _TracePage(operations: widget.operations, offers: widget.offers)
            : _OffersAdminPage(offers: widget.offers),
      3 => _TracePage(operations: widget.operations, offers: widget.offers),
      4 => _IndicatorsPage(
        offers: widget.offers,
        operations: widget.operations,
      ),
      5 => _InstitutionalAccountsPage(),
      _ =>
        widget.role == UserRole.moderador
            ? _ReportPage(
                reports: widget.reports,
                offers: widget.offers,
                onResolve: widget.onResolveReport,
              )
            : _AdminDashboard(
                offers: widget.offers,
                operations: widget.operations,
              ),
    };

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 76,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Row(
          children: [
            Image.asset('assets/agape.png', height: 48),
            const SizedBox(width: 8),
            const Text('Ágape', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          PopupMenuButton<UserRole>(
            tooltip: 'Vista previa como otro tipo de usuario',
            icon: const Icon(Icons.visibility_outlined),
            onSelected: (role) => setState(() {
              previewRole = role;
              previewTab = 0;
            }),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: UserRole.usuario,
                child: Text('Vista previa: Usuario'),
              ),
              PopupMenuItem(
                value: UserRole.comercio,
                child: Text('Vista previa: Restaurante'),
              ),
              PopupMenuItem(
                value: UserRole.banco,
                child: Text('Vista previa: Banco de alimentos'),
              ),
            ],
          ),
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: lime,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              widget.role == UserRole.moderador ? 'Moderador' : 'Administrador',
              style: const TextStyle(
                color: green,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
            label: const Text('Salir'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            Container(
              width: 232,
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                    child: Text(
                      widget.role == UserRole.moderador
                          ? 'MODERACIÓN'
                          : 'ADMINISTRADOR',
                      style: const TextStyle(
                        color: Color(0xFF929B95),
                        fontSize: 10,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ...List.generate(items.length, (index) {
                    final item = items[index];
                    final active = selected == index;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      child: InkWell(
                        onTap: () => setState(() => selected = index),
                        borderRadius: BorderRadius.circular(9),
                        child: Ink(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            color: active ? lime : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                item.$1,
                                size: 19,
                                color: active ? green : const Color(0xFF748078),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.$2,
                                  style: TextStyle(
                                    color: active
                                        ? green
                                        : const Color(0xFF748078),
                                    fontSize: 13,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const Spacer(),
                  Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F7EE),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE6ECDB)),
                    ),
                    child: const Text(
                      'Cada alimento cuenta.\nLo que se rescata hoy puede hacer la diferencia.',
                      style: TextStyle(color: green, height: 1.5, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  UserRole? role;
  int tab = 0;
  String _profileName = '';
  List<Offer> offers = [];
  List<Operation> operations = [];
  List<Report> reports = [];
  bool loading = true;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _offersSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _operationsSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _reportsSubscription;

  @override
  void initState() {
    super.initState();
    loading = false;
  }

  @override
  void dispose() {
    _offersSubscription?.cancel();
    _operationsSubscription?.cancel();
    _reportsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _cancelDataSubscriptions() async {
    await _offersSubscription?.cancel();
    await _operationsSubscription?.cancel();
    await _reportsSubscription?.cancel();
    _offersSubscription = null;
    _operationsSubscription = null;
    _reportsSubscription = null;
  }

  void _watchData(User user, UserRole selectedRole) {
    final firestore = FirebaseFirestore.instance;
    _offersSubscription = firestore
        .collection('offers')
        .snapshots()
        .listen(
          (snapshot) {
            if (!mounted) return;
            setState(() {
              offers = snapshot.docs
                  .map((doc) => Offer.fromJson({...doc.data(), 'id': doc.id}))
                  .toList();
            });
          },
          onError: (Object error) {
            if (mounted) _snack('No se pudieron cargar las publicaciones.');
          },
        );

    Query<Map<String, dynamic>> operationsQuery = firestore.collection(
      'operations',
    );
    if (selectedRole == UserRole.usuario) {
      operationsQuery = operationsQuery.where(
        'requesterUid',
        isEqualTo: user.uid,
      );
    } else if (selectedRole == UserRole.comercio ||
        selectedRole == UserRole.banco) {
      operationsQuery = operationsQuery.where(
        'publisherUid',
        isEqualTo: user.uid,
      );
    }
    _operationsSubscription = operationsQuery.snapshots().listen(
      (snapshot) {
        if (!mounted) return;
        setState(() {
          operations = snapshot.docs
              .map((doc) => Operation.fromJson({...doc.data(), 'id': doc.id}))
              .toList();
        });
      },
      onError: (Object error) {
        if (mounted) _snack('No se pudieron cargar los retiros.');
      },
    );

    if (selectedRole == UserRole.admin || selectedRole == UserRole.moderador) {
      _reportsSubscription = firestore
          .collection('reports')
          .snapshots()
          .listen(
            (snapshot) {
              if (!mounted) return;
              setState(() {
                reports = snapshot.docs
                    .map((doc) => Report.fromJson(doc.data(), doc.id))
                    .toList();
              });
            },
            onError: (Object error) {
              if (mounted) _snack('No se pudieron cargar los reportes.');
            },
          );
    }
  }

  Future<void> reserve(Offer offer) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }

    final firestore = FirebaseFirestore.instance;
    final offerRef = firestore.collection('offers').doc(offer.id);
    final operationRef = firestore.collection('operations').doc();
    final chatRef = firestore
        .collection('chats')
        .doc('${offer.id}_${user.uid}');
    final code = (100000 + Random.secure().nextInt(900000)).toString();
    var claimedDonation = false;
    await firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(offerRef);
      final data = snapshot.data();
      if (data == null ||
          !['sale', 'donation'].contains(data['status']) ||
          data['ownerUid'] == user.uid) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'offer-unavailable',
          message: 'Esta publicación ya no está disponible.',
        );
      }

      final kind = data['status'] as String;
      final publisherUid = data['ownerUid'] as String;
      final publisherName = data['merchant'] as String? ?? offer.merchant;
      DocumentSnapshot<Map<String, dynamic>>? chatSnapshot;
      if (kind == 'donation') {
        chatSnapshot = await transaction.get(chatRef);
      }

      if (chatSnapshot?.exists == true) {
        final chat = chatSnapshot!.data();
        if (chat?['offerId'] != offer.id ||
            chat?['buyerUid'] != user.uid ||
            chat?['sellerUid'] != publisherUid) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'chat-conflict',
            message: 'No se pudo abrir la conversación de esta publicación.',
          );
        }
      }

      transaction.update(offerRef, {
        'status': kind == 'sale' ? 'reserved' : 'claimed',
        'reservedBy': user.uid,
        'operationId': operationRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(operationRef, {
        'offerId': offer.id,
        'code': code,
        'kind': kind,
        'price': kind == 'sale' ? data['price'] : 0,
        'status': 'pending',
        'requesterUid': user.uid,
        'requesterName': _profileName,
        'publisherUid': publisherUid,
        'publisherName': publisherName,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (kind == 'donation') {
        if (chatSnapshot?.exists != true) {
          transaction.set(
            chatRef,
            _newChatData(
              offer: offer,
              buyerUid: user.uid,
              sellerUid: publisherUid,
              buyerName: _profileName,
              sellerName: publisherName,
            ),
          );
        }
        claimedDonation = true;
      }
    });

    if (claimedDonation && mounted) {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _ChatPage(chatId: chatRef.id, onDeliver: deliver),
          ),
        ),
      );
    }
  }

  Future<void> deliver(Operation operation, String code) async {
    final firestore = FirebaseFirestore.instance;
    final operationRef = firestore.collection('operations').doc(operation.id);
    final offerRef = firestore.collection('offers').doc(operation.offerId);
    await firestore.runTransaction((transaction) async {
      final operationSnapshot = await transaction.get(operationRef);
      final offerSnapshot = await transaction.get(offerRef);
      final operationData = operationSnapshot.data();
      final offerData = offerSnapshot.data();
      if (operationData == null ||
          offerData == null ||
          operationData['status'] != 'pending' ||
          operationData['code'] != code ||
          offerData['ownerUid'] != FirebaseAuth.instance.currentUser?.uid) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'invalid-operation',
          message: 'El código no coincide o el retiro ya no está disponible.',
        );
      }

      transaction.update(operationRef, {
        'status': 'delivered',
        'submittedCode': code,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(offerRef, {
        'status': 'delivered',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> closePublication(Offer offer) async {
    await FirebaseFirestore.instance.collection('offers').doc(offer.id).update({
      'status': 'closed',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> addPublication({
    required String name,
    required String category,
    required String units,
    required String allergens,
    required String storage,
    required String address,
    required double kg,
    required double price,
    required double original,
    required String status,
    required List<String> imageUrls,
    required GeoPoint? approximateLocation,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final currentRole = role;
    if (user == null ||
        currentRole == null ||
        ![
          UserRole.usuario,
          UserRole.comercio,
          UserRole.banco,
        ].contains(currentRole)) {
      throw FirebaseAuthException(code: 'permission-denied');
    }
    final profile = await AccountService().getProfile();
    final publisherName = switch (currentRole) {
      UserRole.comercio =>
        profile?['profile']?['businessName'] as String? ?? _profileName,
      UserRole.banco =>
        profile?['profile']?['institutionName'] as String? ?? _profileName,
      _ => _profileName,
    };
    final actualStatus =
        currentRole == UserRole.usuario || currentRole == UserRole.banco
        ? 'donation'
        : status;
    final offerData = <String, dynamic>{
      'name': name,
      'merchant': publisherName,
      'category': category,
      'units': units,
      'allergens': allergens,
      'storage': storage,
      'address': address,
      'kg': kg,
      'price': actualStatus == 'sale' ? price : 0,
      'original': actualStatus == 'sale' ? original : 0,
      'status': actualStatus,
      'imageUrls': imageUrls,
      'categoryCode': category == 'Panadería'
          ? 0
          : category == 'Comida preparada'
          ? 2
          : category == 'Lácteos'
          ? 3
          : 1,
      'ownerUid': user.uid,
      'publisherRole':
          profile?['role'] as String? ??
          switch (currentRole) {
            UserRole.usuario => 'usuario',
            UserRole.comercio => 'restaurante',
            UserRole.banco => 'banco',
            _ => 'usuario',
          },
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (approximateLocation != null) {
      offerData['approximateLocation'] = approximateLocation;
    }
    await FirebaseFirestore.instance.collection('offers').add(offerData);
  }

  Future<void> startChat(Offer offer) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || offer.ownerUid.isEmpty || offer.ownerUid == user.uid) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'No puedes iniciar un chat con esta publicación.',
      );
    }

    final firestore = FirebaseFirestore.instance;
    final offerRef = firestore.collection('offers').doc(offer.id);
    final chatRef = firestore
        .collection('chats')
        .doc('${offer.id}_${user.uid}');
    await firestore.runTransaction((transaction) async {
      final offerSnapshot = await transaction.get(offerRef);
      final chatSnapshot = await transaction.get(chatRef);
      final latestOffer = offerSnapshot.data();
      if (!offerSnapshot.exists ||
          latestOffer == null ||
          latestOffer['ownerUid'] != offer.ownerUid ||
          !['sale', 'donation'].contains(latestOffer['status'])) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'offer-unavailable',
          message: 'Esta publicación ya no está disponible.',
        );
      }

      if (chatSnapshot.exists) {
        final chat = chatSnapshot.data();
        if (chat?['buyerUid'] != user.uid ||
            chat?['sellerUid'] != offer.ownerUid ||
            chat?['offerId'] != offer.id) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'chat-conflict',
            message: 'No se pudo abrir esta conversación.',
          );
        }
        return;
      }

      transaction.set(
        chatRef,
        _newChatData(
          offer: offer,
          buyerUid: user.uid,
          sellerUid: offer.ownerUid,
          buyerName: _profileName,
          sellerName: offer.merchant,
        ),
      );
    });

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ChatPage(chatId: chatRef.id, onDeliver: deliver),
      ),
    );
  }

  Future<void> addReport({
    required String offerId,
    required String reason,
    required String evidence,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || reason.trim().isEmpty || evidence.trim().isEmpty) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'invalid-argument',
        message: 'Completa los detalles del reporte.',
      );
    }
    await FirebaseFirestore.instance.collection('reports').add({
      'offerId': offerId,
      'reason': reason.trim(),
      'evidence': evidence.trim(),
      'reporterUid': user.uid,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> resolveReport(
    Report report,
    bool blockOffer,
    String resolution,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || resolution.trim().isEmpty) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'invalid-argument',
        message: 'Escribe el motivo de la resolución.',
      );
    }
    final batch = FirebaseFirestore.instance.batch();
    batch.update(
      FirebaseFirestore.instance.collection('reports').doc(report.id),
      {
        'status': 'resolved',
        'resolution': resolution.trim(),
        'resolvedBy': user.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
    if (blockOffer) {
      batch.update(
        FirebaseFirestore.instance.collection('offers').doc(report.offerId),
        {'status': 'blocked', 'updatedAt': FieldValue.serverTimestamp()},
      );
    }
    await batch.commit();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _passwordReset(String email) async {
    try {
      await AccountService().sendPasswordReset(email);
      _snack('Te enviamos un enlace para restablecer la contraseña.');
    } on FirebaseAuthException catch (error) {
      _snack(
        error.code == 'invalid-email'
            ? 'El correo no tiene un formato válido.'
            : 'No se pudo enviar el enlace de recuperación.',
      );
    }
  }

  Future<void> _credentialsLogin(String email, String password) async {
    try {
      final service = AccountService();
      await service.signIn(email: email, password: password);
      final user = service.auth.currentUser;
      if (user == null) throw FirebaseAuthException(code: 'no-user');

      await user.reload();
      if (!user.emailVerified) {
        await AccountService().resendVerificationEmail();
        _snack(
          'Verifica tu correo antes de entrar. Hemos enviado un nuevo enlace.',
        );
        await service.signOut();
        return;
      }

      final snapshot = await service.firestore
          .collection('users')
          .doc(user.uid)
          .get();
      final data = snapshot.data();
      if (data == null) {
        throw FirebaseAuthException(code: 'user-profile-missing');
      }

      final accountRole = data['role'] as String?;
      final status = data['status'] as String?;
      final isInternalRole =
          accountRole == 'admin' || accountRole == 'moderador';
      final isPublicUser = accountRole == 'usuario' || accountRole == 'cliente';
      if (isInternalRole) {
        final token = await user.getIdTokenResult(true);
        if (token.claims?['role'] != accountRole) {
          _snack('Tu cuenta no tiene permisos administrativos activos.');
          await service.signOut();
          return;
        }
      }
      if (isPublicUser && status != 'activo') {
        await service.firestore.collection('users').doc(user.uid).update({
          'emailVerified': true,
          'status': 'activo',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else if (['restaurante', 'banco'].contains(accountRole) &&
          status != 'activo') {
        final rejected = status == 'rechazado';
        final reviewReason = data['reviewReason'] as String?;
        _snack(
          rejected
              ? 'Tu solicitud fue rechazada. ${reviewReason?.isNotEmpty == true ? reviewReason : 'Comunícate con administración.'}'
              : 'Tu cuenta institucional está pendiente de revisión administrativa.',
        );
        await service.signOut();
        return;
      }

      final selectedRole = switch (accountRole) {
        'usuario' || 'cliente' => UserRole.usuario,
        'restaurante' => UserRole.comercio,
        'banco' => UserRole.banco,
        'moderador' => UserRole.moderador,
        'admin' => UserRole.admin,
        _ => null,
      };
      if (selectedRole == null) {
        _snack('Tu cuenta no tiene un rol válido.');
        await service.signOut();
        return;
      }
      if (kIsWeb &&
          ((!mobilePreview && !isInternalRole) ||
              (mobilePreview && isInternalRole))) {
        _snack(
          mobilePreview
              ? 'Las cuentas administrativas solo pueden entrar desde la web de administración.'
              : 'La versión web es exclusiva para administradores y moderadores.',
        );
        await service.signOut();
        return;
      }

      await _cancelDataSubscriptions();
      final profile = data['profile'] as Map<String, dynamic>? ?? {};
      _profileName = switch (selectedRole) {
        UserRole.comercio =>
          profile['businessName'] as String? ??
              data['fullName'] as String? ??
              user.displayName ??
              '',
        UserRole.banco =>
          profile['institutionName'] as String? ??
              data['fullName'] as String? ??
              user.displayName ??
              '',
        _ => data['fullName'] as String? ?? user.displayName ?? '',
      };
      if (_profileName.trim().isEmpty) {
        throw FirebaseAuthException(code: 'user-profile-missing');
      }
      setState(() => role = selectedRole);
      tab = 0;
      _watchData(user, selectedRole);
    } on FirebaseAuthException catch (error) {
      _snack(switch (error.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'invalid-login-credentials' => 'Correo o contraseña incorrectos.',
        'user-not-found' => 'No existe una cuenta con ese correo.',
        'too-many-requests' => 'Demasiados intentos. Espera unos minutos.',
        'network-request-failed' => 'No hay conexión con Firebase.',
        'no-user' => 'No se pudo identificar tu cuenta.',
        'user-profile-missing' => 'No encontramos tu perfil en Firestore.',
        _ => 'No se pudo iniciar sesión. ${error.message ?? ''}',
      });
    } catch (_) {
      _snack('No se pudo iniciar sesión con Firebase.');
    }
  }

  Future<void> _logout() async {
    await _cancelDataSubscriptions();
    await AccountService().signOut();
    if (!mounted) return;
    setState(() {
      role = null;
      offers = [];
      operations = [];
      reports = [];
      tab = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (role == null) {
      return LoginPage(
        onCredentialsLogin: _credentialsLogin,
        onPasswordReset: _passwordReset,
      );
    }

    if (role == UserRole.admin || role == UserRole.moderador) {
      return AdminShell(
        role: role!,
        offers: offers,
        operations: operations,
        reports: reports,
        onResolveReport: resolveReport,
        onLogout: _logout,
      );
    }
    return MobileShell(
      role: role!,
      tab: tab,
      offers: offers,
      operations: operations,
      onTab: (value) => setState(() => tab = value),
      onReserve: reserve,
      onDeliver: deliver,
      onAddPublication: addPublication,
      onAddReport: addReport,
      onClosePublication: closePublication,
      onStartChat: startChat,
      onLogout: _logout,
    );
  }
}
