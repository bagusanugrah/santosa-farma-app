import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/transaction.dart';
import '../providers/web_orders_provider.dart';
import '../services/supabase_service.dart';
import '../widgets/process_web_order_dialog.dart';
import '../widgets/receipt_dialog.dart';
import 'qr_scanner_screen.dart';

class WebOrdersScreen extends StatefulWidget {
  const WebOrdersScreen({super.key});

  @override
  State<WebOrdersScreen> createState() => _WebOrdersScreenState();
}

class _WebOrdersScreenState extends State<WebOrdersScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final currency = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
  final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<TransactionModel> _filterOrders(List<TransactionModel> allOrders, int tabIndex) {
    var activeOrders = allOrders.where((o) => o.status != 'dibatalkan').toList();

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      final cleanQDigits = q.replaceAll(RegExp(r'[^0-9]'), '');

      activeOrders = activeOrders.where((o) {
        final matchInvoice = o.invoiceNo.toLowerCase().contains(q);
        final matchName = (o.customerName ?? '').toLowerCase().contains(q);

        final cleanPhone = (o.customerPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
        final matchPhone = (cleanQDigits.isNotEmpty && cleanPhone.contains(cleanQDigits)) ||
            (o.customerPhone ?? '').toLowerCase().contains(q);

        final matchItems = o.items.any((item) => item.productName.toLowerCase().contains(q));

        return matchInvoice || matchName || matchPhone || matchItems;
      }).toList();
    }

    switch (tabIndex) {
      case 1: // Belum Dibayar (Pending)
        return activeOrders.where((o) => o.status == 'pending').toList();
      case 2: // Siap Diambil (Lunas)
        return activeOrders.where((o) => o.status == 'paid').toList();
      case 3: // Sudah Diambil / Selesai
        return activeOrders.where((o) => o.status == 'diambil' || o.status == 'selesai').toList();
      default:
        return activeOrders;
    }
  }

  Future<void> _confirmPickupOrder(
    BuildContext context,
    TransactionModel order,
    WebOrdersProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmPickupDialog(invoiceNo: order.invoiceNo),
    );

    if (confirmed != true) return;

    final updated = await provider.verifyPickup(order.invoiceNo);
    if (updated != null && context.mounted) {
      showDialog(
        context: context,
        builder: (_) => ReceiptDialog(transaction: updated),
      );
    }
  }

  Future<void> _confirmDeleteOrder(BuildContext context, TransactionModel order, WebOrdersProvider provider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan & Hapus Pesanan?'),
        content: Text('Pesanan ${order.invoiceNo} akan dibatalkan dan dihapus secara permanen.'),
        actions: [
          TextButton(
            child: const Text('Kembali'),
            onPressed: () => Navigator.pop(ctx, false),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Ya, Hapus Pesanan'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await SupabaseService.instance.cancelWebOrder(order.id);
      provider.loadOrders();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pesanan ${order.invoiceNo} telah dihapus permanen.'),
            backgroundColor: Colors.red[700],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus pesanan: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildStatusBadge(TransactionModel order) {
    Color bg;
    Color text;
    String label;

    switch (order.status) {
      case 'paid':
        bg = const Color(0xFFDCFCE7);
        text = const Color(0xFF15803D);
        label = 'Siap Diambil di Toko (LUNAS)';
        break;
      case 'diambil':
      case 'selesai':
        bg = const Color(0xFFEFF6FF);
        text = const Color(0xFF1D4ED8);
        label = 'Sudah Selesai';
        break;
      case 'pending':
        bg = const Color(0xFFFEF3C7);
        text = const Color(0xFFB45309);
        label = order.isPayAtPharmacy ? 'Bayar di Kasir (Apotek)' : 'Menunggu Bayar Online';
        break;
      case 'dibatalkan':
        bg = const Color(0xFFFEE2E2);
        text = const Color(0xFFDC2626);
        label = 'Dibatalkan';
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        text = const Color(0xFF475569);
        label = order.status.toUpperCase();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(color: text, fontWeight: FontWeight.bold, fontSize: 11),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final webOrdersProvider = context.watch<WebOrdersProvider>();
    final isWideTopBar = MediaQuery.of(context).size.width >= 680;

    final searchField = TextField(
      controller: _searchController,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        hintText: 'Cari no. invoice (INV-...), nama, atau HP...',
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF0891B2)),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF0891B2), width: 1.5),
        ),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
      ),
      onChanged: (val) => setState(() => _searchQuery = val.trim()),
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
    );

    final scanQrButton = FilledButton.icon(
      icon: const Icon(Icons.qr_code_scanner, size: 18),
      label: const Text(
        'Scan QR Pengambilan Obat',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF0E7490),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const QrScannerScreen()),
        );
      },
    );

    final refreshButton = IconButton.outlined(
      tooltip: 'Muat Ulang Pesanan',
      icon: const Icon(Icons.refresh, color: Color(0xFF0E7490)),
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        padding: const EdgeInsets.all(10),
      ),
      onPressed: () => webOrdersProvider.loadOrders(),
    );

    return Column(
      children: [
        // Top Action Bar: Search Bar + Scan QR + Refresh
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: isWideTopBar
                  ? Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 10),
                        scanQrButton,
                        const SizedBox(width: 8),
                        refreshButton,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: scanQrButton),
                            const SizedBox(width: 10),
                            refreshButton,
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),

        // Filter Tabs
        Container(
          color: Colors.white,
          width: double.infinity,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: const Color(0xFF0E7490),
                unselectedLabelColor: const Color(0xFF64748B),
                indicatorColor: const Color(0xFF0891B2),
                indicatorWeight: 3,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                tabs: [
                  Tab(text: 'Semua (${_filterOrders(webOrdersProvider.orders, 0).length})'),
                  Tab(text: 'Belum Dibayar (${_filterOrders(webOrdersProvider.orders, 1).length})'),
                  Tab(text: 'Siap Diambil (${_filterOrders(webOrdersProvider.orders, 2).length})'),
                  Tab(text: 'Sudah Selesai (${_filterOrders(webOrdersProvider.orders, 3).length})'),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),

        // Orders List
        Expanded(
          child: webOrdersProvider.isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF0891B2)))
              : TabBarView(
                  controller: _tabController,
                  children: List.generate(4, (tabIndex) {
                    final filtered = _filterOrders(webOrdersProvider.orders, tabIndex);

                    if (filtered.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _searchQuery.isNotEmpty ? Icons.search_off : Icons.inbox_outlined,
                                size: 56,
                                color: Colors.grey[300],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'Pesanan tidak ditemukan'
                                    : 'Belum ada transaksi di tab ini',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'Tidak ada pesanan dengan kata kunci "$_searchQuery" di tab ini.'
                                    : 'Pesanan online yang masuk melalui website akan otomatis tampil di sini',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                              ),
                              if (_searchQuery.isNotEmpty && tabIndex != 0) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.search, size: 16),
                                  label: const Text('Cari di Tab "Semua"'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF0891B2),
                                    side: const BorderSide(color: Color(0xFF0891B2)),
                                  ),
                                  onPressed: () => _tabController.animateTo(0),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () => webOrdersProvider.loadOrders(),
                      color: const Color(0xFF0891B2),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final order = filtered[index];
                          return Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 860),
                              child: Card(
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Order Header
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            order.invoiceNo,
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                                          ),
                                          Text(
                                            dateFormat.format(order.createdAt),
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                          ),
                                        ],
                                      ),
                                      _buildStatusBadge(order),
                                    ],
                                  ),
                                  const Divider(height: 20),

                                  // Customer Details
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.person, size: 16, color: Color(0xFF64748B)),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              order.customerName ?? 'Pelanggan Web',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (order.customerPhone != null)
                                        InkWell(
                                          onTap: () {
                                            final phone = order.customerPhone!.replaceAll(RegExp(r'[^0-9]'), '');
                                            launchUrl(Uri.parse('https://wa.me/$phone'));
                                          },
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.chat, size: 14, color: Color(0xFF16A34A)),
                                              const SizedBox(width: 4),
                                              Text(
                                                order.customerPhone!,
                                                style: const TextStyle(
                                                  color: Color(0xFF16A34A),
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),

                                  // Items
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      children: order.items.map((item) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${item.qty}x ${item.productName}',
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                currency.format(item.subtotal),
                                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Total & Action Button (Wrap prevents overflow on narrow smartphones)
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 12,
                                    runSpacing: 10,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('Total Pesanan', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                          Text(
                                            currency.format(order.total),
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0E7490)),
                                          ),
                                        ],
                                      ),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (order.status == 'pending') ...[
                                            IconButton(
                                              tooltip: 'Batalkan & Hapus Pesanan',
                                              icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                              onPressed: () => _confirmDeleteOrder(context, order, webOrdersProvider),
                                            ),
                                            if (order.isPayAtPharmacy)
                                              FilledButton.icon(
                                                icon: const Icon(Icons.point_of_sale, size: 16),
                                                label: const Text('Edit & Bayar di Kasir'),
                                                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0891B2)),
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (_) => ProcessWebOrderDialog(order: order),
                                                  );
                                                },
                                              )
                                            else
                                              OutlinedButton.icon(
                                                icon: const Icon(Icons.sync, size: 16),
                                                label: const Text('Cek Status Midtrans'),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: const Color(0xFFB45309),
                                                  side: const BorderSide(color: Color(0xFFFCD34D)),
                                                ),
                                                onPressed: () => webOrdersProvider.loadOrders(),
                                              ),
                                          ],
                                          if (order.status == 'paid')
                                            FilledButton.icon(
                                              icon: const Icon(Icons.handshake, size: 16),
                                              label: const Text('Serah Terima Obat'),
                                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0891B2)),
                                              onPressed: () => _confirmPickupOrder(context, order, webOrdersProvider),
                                            ),
                                          if (order.status == 'diambil' || order.status == 'selesai')
                                            OutlinedButton.icon(
                                              icon: const Icon(Icons.print, size: 16),
                                              label: const Text('Struk'),
                                              onPressed: () {
                                                showDialog(
                                                  context: context,
                                                  builder: (_) => ReceiptDialog(transaction: order),
                                                );
                                              },
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                            ),
                          );
                        },
                      ),
                    );
                  }),
                ),
        ),
      ],
    );
  }
}

class _ConfirmPickupDialog extends StatefulWidget {
  final String invoiceNo;

  const _ConfirmPickupDialog({required this.invoiceNo});

  @override
  State<_ConfirmPickupDialog> createState() => _ConfirmPickupDialogState();
}

class _ConfirmPickupDialogState extends State<_ConfirmPickupDialog> {
  final TextEditingController _controller = TextEditingController();

  String get _expectedInvoice => widget.invoiceNo.trim();

  bool get _isMatched =>
      _controller.text.trim().toLowerCase() == _expectedInvoice.toLowerCase();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasTyped = _controller.text.trim().isNotEmpty;
    final matched = _isMatched;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Row(
        children: [
          Icon(Icons.handshake_outlined, color: Color(0xFF0E7490)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Konfirmasi Serah Terima Obat',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Pastikan pelanggan sudah berada di apotek dan seluruh obat sesuai sebelum menyerahkan pesanan.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nomor Invoice Pesanan:',
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _expectedInvoice,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: Color(0xFF0F172A),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ketik ulang nomor invoice di atas secara lengkap (tidak case sensitive):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: _expectedInvoice,
                    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: matched ? const Color(0xFF16A34A) : const Color(0xFF0891B2),
                        width: 1.5,
                      ),
                    ),
                    suffixIcon: hasTyped
                        ? Icon(
                            matched ? Icons.check_circle : Icons.error_outline,
                            color: matched ? const Color(0xFF16A34A) : Colors.amber[700],
                            size: 18,
                          )
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    if (_isMatched) {
                      Navigator.pop(context, true);
                    }
                  },
                ),
                if (hasTyped && !matched) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Nomor invoice belum sesuai lengkap.',
                    style: TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF0891B2),
          ),
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Ya, Serahkan Obat'),
          onPressed: matched ? () => Navigator.pop(context, true) : null,
        ),
      ],
    );
  }
}
