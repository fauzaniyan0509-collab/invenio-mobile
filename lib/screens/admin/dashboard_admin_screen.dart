import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/api_config.dart';
import 'peta_lokasi_screen.dart';

class DashboardAdminScreen extends StatefulWidget {
  const DashboardAdminScreen({super.key});

  @override
  State<DashboardAdminScreen> createState() => _DashboardAdminScreenState();
}

class _DashboardAdminScreenState extends State<DashboardAdminScreen> {
  String _token = '';
  String _userName = 'Staf Admin';
  String _userRole = 'admin';
  List<dynamic> _allLoans = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initAndFetchLoans();
  }

  Future<void> _initAndFetchLoans() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _token = prefs.getString('auth_token') ?? '';
      _userName = prefs.getString('user_name') ?? 'Staf Admin';
      _userRole = prefs.getString('user_role') ?? 'admin';
    });
    await _fetchLoans();
  }

  Future<void> _fetchLoans() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/loans?per_page=100'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final rawData = body['data'];
        List<dynamic> items = [];

        if (rawData is List) {
          items = rawData;
        } else if (rawData is Map && rawData['data'] is List) {
          items = rawData['data'];
        }

        setState(() {
          _allLoans = items;
          _isLoading = false;
        });
      } else if (response.statusCode == 401) {
        throw Exception('Sesi login telah berakhir (401). Silakan login ulang.');
      } else {
        throw Exception('Gagal memuat data sirkulasi (Kode: ${response.statusCode}).');
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // Aksi Setujui Pengajuan (POST /loans/{id}/setujui)
  Future<void> _approveLoan(int loanId, String kodeTransaksi) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/loans/$loanId/setujui'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );

      final body = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pengajuan $kodeTransaksi berhasil disetujui!'),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchLoans();
      } else {
        throw Exception(body['message'] ?? 'Gagal menyetujui pengajuan.');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  // Dialog & Aksi Tolak Pengajuan (POST /loans/{id}/tolak)
  Future<void> _showRejectDialog(int loanId, String kodeTransaksi) async {
    final alasanController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Tolak Pengajuan $kodeTransaksi"),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: alasanController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: "Alasan Penolakan (Wajib)",
              hintText: "Contoh: Alat sedang dalam jadwal kalibrasi / liputan luar kota",
              border: OutlineInputBorder(),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return "Alasan penolakan wajib diisi";
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Batal"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text("Tolak Pengajuan"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/loans/$loanId/tolak'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'catatan': alasanController.text.trim(),
          'alasan_penolakan': alasanController.text.trim(),
        }),
      );

      final body = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pengajuan $kodeTransaksi telah ditolak.'),
            backgroundColor: Colors.orange.shade800,
          ),
        );
        _fetchLoans();
      } else {
        throw Exception(body['message'] ?? 'Gagal menolak pengajuan.');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  // Logout (POST /auth/logout & hapus sesi token)
  Future<void> _handleLogout() async {
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/logout'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');

    if (!mounted) return;
    Navigator.pop(context);
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'diajukan':
        return Colors.amber.shade800;
      case 'disetujui':
        return Colors.blue.shade700;
      case 'dipinjam':
        return Colors.indigo;
      case 'dikembalikan':
        return Colors.green.shade700;
      case 'ditolak':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  Widget _buildLoanList(List<dynamic> loans, {required bool isPendingTab}) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _fetchLoans,
                icon: const Icon(Icons.refresh),
                label: const Text("Coba Lagi"),
              ),
            ],
          ),
        ),
      );
    }
    if (loans.isEmpty) {
      return Center(
        child: Text(
          isPendingTab
              ? "Tidak ada pengajuan baru yang menunggu persetujuan."
              : "Belum ada data sirkulasi pada kategori ini.",
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchLoans,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: loans.length,
        itemBuilder: (context, index) {
          final loan = loans[index];
          final int id = loan['id'] ?? 0;
          final String kode = loan['kode_transaksi'] ?? 'TRX-#$id';
          final String nama = loan['nama_peminjam'] ?? '-';
          final String nip = loan['nip_peminjam'] ?? '-';
          final String divisi = loan['divisi'] ?? '-';
          final String keperluan = loan['keperluan'] ?? '-';
          final String tglPinjam = loan['tanggal_pinjam'] ?? '-';
          final String batasKembali = loan['batas_kembali'] ?? '-';
          final String status = (loan['status'] ?? 'diajukan').toString();
          final List<dynamic> details = loan['details'] ?? loan['items'] ?? [];

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header: Kode Transaksi & Badge Status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        kode,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.indigo,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusColor(status).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _statusColor(status),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16),

                  // Identitas Peminjam
                  Text(
                    "$nama ($nip)",
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    "Divisi: $divisi",
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Keperluan: $keperluan",
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Jadwal: $tglPinjam s/d $batasKembali",
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),

                  // Daftar Barang yang Diajukan
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Alat yang Diajukan:",
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          ...details.map((d) {
                            final itemObj = d['item'] ?? d;
                            final itemName = itemObj['nama_barang'] ??
                                itemObj['name'] ??
                                'Alat';
                            final qty = d['jumlah'] ?? d['qty'] ?? 1;
                            return Text(
                              "• $itemName ($qty unit)",
                              style: const TextStyle(fontSize: 12),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],

                  // Tombol Otorisasi (Khusus status 'diajukan')
                  if (status.toLowerCase() == 'diajukan') ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showRejectDialog(id, kode),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side: const BorderSide(color: Colors.red),
                            ),
                            icon: const Icon(Icons.close, size: 18),
                            label: const Text("Tolak"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _approveLoan(id, kode),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text("Setujui"),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingLoans = _allLoans
        .where((l) => (l['status'] ?? '').toString().toLowerCase() == 'diajukan')
        .toList();
    final activeLoans = _allLoans.where((l) {
      final s = (l['status'] ?? '').toString().toLowerCase();
      return s == 'disetujui' || s == 'dipinjam';
    }).toList();
    final historyLoans = _allLoans.where((l) {
      final s = (l['status'] ?? '').toString().toLowerCase();
      return s == 'ditolak' || s == 'dikembalikan';
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Sirkulasi Admin", style: TextStyle(fontSize: 17)),
              Text(
                "$_userName (${_userRole.toUpperCase()})",
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ),
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          actions: [
            // Tombol Lihat Peta Lokasi Login (UC-03)
            IconButton(
              tooltip: "Peta Lokasi Login",
              icon: const Icon(Icons.map_outlined),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PetaLokasiScreen()),
                );
              },
            ),
            IconButton(
              tooltip: "Refresh Data",
              icon: const Icon(Icons.refresh),
              onPressed: _fetchLoans,
            ),
            IconButton(
              tooltip: "Logout",
              icon: const Icon(Icons.logout),
              onPressed: _handleLogout,
            ),
          ],
          bottom: TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            tabs: [
              Tab(text: "Menunggu (${pendingLoans.length})"),
              Tab(text: "Aktif (${activeLoans.length})"),
              Tab(text: "Riwayat (${historyLoans.length})"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildLoanList(pendingLoans, isPendingTab: true),
            _buildLoanList(activeLoans, isPendingTab: false),
            _buildLoanList(historyLoans, isPendingTab: false),
          ],
        ),
      ),
    );
  }
}