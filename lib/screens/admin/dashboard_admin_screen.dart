import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/api_config.dart';
import 'barang_admin_screen.dart';
import 'kategori_admin_screen.dart';
import 'peta_lokasi_screen.dart';

/// Halaman Dashboard Sirkulasi Staf (UC-04 & UC-05) dengan sistem 3 Tab: Pengajuan, Aktif, dan Riwayat.
/// Menampilkan daftar transaksi peminjaman serta tombol aksi sesuai peran login (`admin` vs `petugas`).
class DashboardAdminScreen extends StatefulWidget {
  const DashboardAdminScreen({super.key});

  @override
  State<DashboardAdminScreen> createState() => _DashboardAdminScreenState();
}

/// State pengelola sesi staf, daftar seluruh transaksi peminjaman, dan aksi persetujuan/serah-terima/verifikasi.
class _DashboardAdminScreenState extends State<DashboardAdminScreen> {
  String _token = ''; // Bearer Token Sanctum dari SharedPreferences
  String _userName = 'Staf Admin'; // Nama staf login di AppBar
  String _userRole = 'admin'; // Role ('admin' / 'petugas') penentu aksi
  List<dynamic> _allLoans = []; // Semua data sirkulasi dari API /loans
  bool _isLoading = true; // Status loading fetch data sirkulasi
  String? _errorMessage; // Pesan error API atau sesi 401

  /// Dipanggil saat dashboard terbuka untuk memuat token/profil lokal lalu mengambil data peminjaman.
  @override
  void initState() {
    super.initState();
    _initAndFetchLoans();
  }

  /// [BACA DATA] Membaca token, nama, dan role staf dari `SharedPreferences`, lalu memanggil `_fetchLoans()`.
  Future<void> _initAndFetchLoans() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _token = prefs.getString('auth_token') ?? '';
      _userName = prefs.getString('user_name') ?? 'Staf Admin';
      _userRole = (prefs.getString('user_role') ?? 'admin').toLowerCase();
    });
    await _fetchLoans();
  }

  /// [BACA DATA] Mengambil daftar transaksi peminjaman dari API `GET /loans?per_page=100` dengan Bearer Token.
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
        throw Exception(
            'Gagal memuat data sirkulasi (Kode: ${response.statusCode}).');
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  /// Aksi 1 (Khusus Role `admin`): Menyetujui pengajuan peminjaman via `POST /loans/{id}/setujui`.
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

  /// Aksi 2 (Khusus Role `admin`): Menampilkan dialog pengisian alasan penolakan lalu mengirim `POST /loans/{id}/tolak`.
  Future<void> _showRejectDialog(int loanId, String kodeTransaksi) async {
    final alasanController = TextEditingController(); // Input alasan tolak
    final formKey = GlobalKey<FormState>(); // Kunci validasi dialog tolak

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
              hintText:
                  "Contoh: Alat sedang dalam jadwal kalibrasi / liputan luar kota",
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
          'alasan': alasanController.text.trim(),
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

  /// Aksi 3 (Khusus Role `petugas`): Mengonfirmasi serah terima fisik alat ke peminjam via `POST /loans/{id}/serah-terima` (stok berkurang).
  Future<void> _handoverLoan(int loanId, String kodeTransaksi) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Serah Terima $kodeTransaksi"),
        content: const Text(
          "Konfirmasi penyerahan fisik alat kepada peminjam? Stok tersedia akan otomatis berkurang.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Batal"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Serahkan Alat"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/loans/$loanId/serah-terima'),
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
            content: Text(
                'Alat untuk $kodeTransaksi berhasil diserahkan (Status: DIPINJAM).'),
            backgroundColor: Colors.indigo.shade700,
          ),
        );
        _fetchLoans();
      } else {
        throw Exception(body['message'] ?? 'Gagal memproses serah terima.');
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

  /// Aksi 4 (Khusus Role `petugas`): Menampilkan dialog pemeriksaan kondisi alat kembali lalu mengirim `POST /loans/{id}/verifikasi`.
  Future<void> _showVerifyReturnDialog(int loanId, String kodeTransaksi) async {
    String hasilPemeriksaan = 'baik_lengkap'; // Pilihan radio kondisi kembali
    final catatanController = TextEditingController(); // Input catatan petugas (opsional)

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text("Verifikasi Kembali $kodeTransaksi"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Hasil Pemeriksaan Fisik Alat:",
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 8),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Baik & Lengkap",
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text("Semua unit kembali utuh",
                      style: TextStyle(fontSize: 12)),
                  value: 'baik_lengkap',
                  groupValue: hasilPemeriksaan,
                  activeColor: Colors.green.shade700,
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => hasilPemeriksaan = val);
                    }
                  },
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Rusak / Hilang",
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text("Terdapat kerusakan atau kekurangan",
                      style: TextStyle(fontSize: 12)),
                  value: 'rusak_hilang',
                  groupValue: hasilPemeriksaan,
                  activeColor: Colors.red.shade700,
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => hasilPemeriksaan = val);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: catatanController,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: "Catatan Pemeriksaan (Opsional)",
                    hintText: "Contoh: Lensa bersih, baterai penuh, lengkap",
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Batal"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text("Selesaikan & Pulihkan Stok"),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    try {
      final catatanTrimmed = catatanController.text.trim();
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/loans/$loanId/verifikasi'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'hasil_pemeriksaan': hasilPemeriksaan,
          'catatan': catatanTrimmed.isEmpty ? null : catatanTrimmed,
        }),
      );

      final body = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Pengembalian $kodeTransaksi selesai diverifikasi (Status: SELESAI).'),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchLoans();
      } else {
        throw Exception(
            body['message'] ?? 'Gagal memverifikasi pengembalian.');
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

  /// Memanggil API `POST /auth/logout` untuk mencabut token di server, menghapus `auth_token` lokal, lalu kembali ke halaman sebelumnya.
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

  /// Mengembalikan warna badge sesuai teks status transaksi (`diajukan`, `disetujui`, `dipinjam`, `terlambat`, `selesai`, `ditolak`).
  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'diajukan':
        return Colors.amber.shade800;
      case 'disetujui':
        return Colors.blue.shade700;
      case 'dipinjam':
        return Colors.indigo;
      case 'terlambat':
        return Colors.deepOrange.shade700;
      case 'selesai':
      case 'dikembalikan':
        return Colors.green.shade700;
      case 'ditolak':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  /// Merender tombol aksi pada kartu transaksi secara kondisional berdasarkan `_userRole` dan status transaksi saat ini.
  Widget _buildActionButtons(int id, String kode, String status) {
    final normalizedStatus = status.toLowerCase();

    // Role 'admin': Setujui & Tolak pada status 'diajukan'
    if (_userRole == 'admin' && normalizedStatus == 'diajukan') {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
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
      );
    }

    // Role 'petugas': Serah Terima pada status 'disetujui'
    if (_userRole == 'petugas' && normalizedStatus == 'disetujui') {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _handoverLoan(id, kode),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.inventory_2_outlined, size: 18),
            label: const Text("Serahkan Alat ke Peminjam"),
          ),
        ),
      );
    }

    // Role 'petugas': Verifikasi Pengembalian / Selesai pada status 'dipinjam' atau 'terlambat'
    if (_userRole == 'petugas' &&
        (normalizedStatus == 'dipinjam' || normalizedStatus == 'terlambat')) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _showVerifyReturnDialog(id, kode),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.assignment_turned_in_outlined, size: 18),
            label: const Text("Verifikasi Kembali (Selesai)"),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  /// Membangun daftar kartu transaksi untuk satu tab beserta penanganan kondisi loading, error, data kosong, dan tarik-untuk-refresh.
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
          final loan = loans[index]; // 1 objek transaksi peminjaman dari LoanResource
          final int id = loan['id'] ?? 0; // ID transaksi di database
          final String kode = (loan['kode_transaksi'] ?? 'TRX-#$id').toString(); // Kode unik transaksi

          final Map<String, dynamic>? peminjamObj = // Objek relasi 'peminjam' jika tersedia
              loan['peminjam'] is Map<String, dynamic>
                  ? loan['peminjam'] as Map<String, dynamic>
                  : null;

          // Mapping identitas peminjam dengan fallback dari field datar maupun objek relasi
          final String nama =
              (loan['peminjam_nama'] ?? peminjamObj?['nama'] ?? '-')
                  .toString();
          final String nip =
              (loan['peminjam_nip'] ?? peminjamObj?['nim'] ?? '-').toString();
          final String divisi =
              (loan['peminjam_divisi'] ?? peminjamObj?['divisi'] ?? '-')
                  .toString();
          final String keperluan = (loan['keperluan'] ?? '-').toString(); // Tujuan peminjaman
          final String tglPinjam = (loan['tanggal_pinjam'] ?? '-').toString(); // Tanggal mulai pinjam
          final String batasKembali = (loan['batas_kembali'] ?? '-').toString(); // Jatuh tempo kembali
          final String status = (loan['status'] ?? 'diajukan').toString(); // Status terkini transaksi
          final List<dynamic> items = // Daftar detail barang yang dipinjam
              (loan['items'] is List) ? loan['items'] as List<dynamic> : [];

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

                  // Daftar Barang yang Diajukan (LoanResource -> items[])
                  if (items.isNotEmpty) ...[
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
                          ...items.map((d) {
                            final kodeAlat = (d['kode'] ?? '').toString(); // Kode inventaris alat
                            final namaAlat = (d['nama'] ?? 'Alat').toString(); // Nama alat dipinjam
                            final qty = d['jumlah'] ?? 1; // Jumlah unit dipinjam
                            final label = kodeAlat.isNotEmpty // Format label tampil
                                ? '[$kodeAlat] $namaAlat ($qty unit)'
                                : '$namaAlat ($qty unit)';
                            return Text(
                              "• $label",
                              style: const TextStyle(fontSize: 12),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],

                  // Tombol Aksi Sesuai Role ('admin' / 'petugas')
                  _buildActionButtons(id, kode, status),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Membangun kerangka dashboard ber-Tab (`Pengajuan`, `Aktif`, `Riwayat`) dengan menu pintasan ke Peta Lokasi Login, Refresh, dan Logout.
  @override
  Widget build(BuildContext context) {
    // Pisahkan transaksi ke 3 tab: Pengajuan, Aktif, dan Riwayat
    final pendingLoans = _allLoans
        .where((l) => (l['status'] ?? '').toString().toLowerCase() == 'diajukan')
        .toList();
    final activeLoans = _allLoans.where((l) {
      final s = (l['status'] ?? '').toString().toLowerCase();
      return s == 'disetujui' || s == 'dipinjam' || s == 'terlambat';
    }).toList();
    final historyLoans = _allLoans.where((l) {
      final s = (l['status'] ?? '').toString().toLowerCase();
      return s == 'selesai' || s == 'ditolak';
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Sirkulasi Admin",
                style: TextStyle(fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                "$_userName (${_userRole.toUpperCase()})",
                style: const TextStyle(fontSize: 11, color: Colors.white70),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          actions: [
            // Tombol Kelola Barang (CRUD Barang)
            IconButton(
              tooltip: "Kelola Barang",
              icon: const Icon(Icons.inventory_2_outlined),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BarangAdminScreen(),
                  ),
                );
              },
            ),
            // Tombol Kelola Kategori (Tambah & Delete API kategori)
            IconButton(
              tooltip: "Kelola Kategori",
              icon: const Icon(Icons.category_outlined),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const KategoriAdminScreen(),
                  ),
                );
              },
            ),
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