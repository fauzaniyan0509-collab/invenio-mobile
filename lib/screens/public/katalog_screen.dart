import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../config/api_config.dart';
import '../admin/login_admin_screen.dart';
import 'detail_item_screen.dart';
import 'form_peminjaman_screen.dart';

/// Halaman utama Portal Publik (UC-01):
/// Menampilkan katalog peralatan inventaris tanpa login, dilengkapi pencarian,
/// filter kategori, tombol ajukan pinjam, serta akses ke Portal Staf.
class KatalogScreen extends StatefulWidget {
  const KatalogScreen({super.key});

  @override
  State<KatalogScreen> createState() => _KatalogScreenState();
}

/// State pengelola pencarian, filter kategori, pengambilan data API, dan tampilan grid katalog.
class _KatalogScreenState extends State<KatalogScreen> {
  final TextEditingController _cSearch = TextEditingController(); // Input teks kotak pencarian

  List<dynamic> _daftarItems = []; // Barang tampil setelah filter
  List<dynamic> _daftarSemuaItems = []; // Cache seluruh barang dari API
  List<dynamic> _daftarKategori = []; // Opsi dropdown kategori

  int? _kategoriTerpilihId; // ID kategori terpilih (null = semua)
  bool _isLoading = true; // Status loading fetch API
  String? _errorMessage; // Pesan error jika API gagal

  /// Mengambil daftar kategori dan barang secara paralel saat layar pertama kali dibuka.
  @override
  void initState() {
    super.initState();
    _muatDataAwal();
  }

  /// Membersihkan controller input pencarian agar tidak terjadi kebocoran memori.
  @override
  void dispose() {
    _cSearch.dispose();
    super.dispose();
  }

  /// Mengubah nilai dinamis dari JSON API menjadi angka integer dengan aman.
  int _toInt(dynamic val) {
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '') ?? 0;
  }

  /// Menjalankan pengambilan data kategori dan barang secara bersamaan (Future.wait).
  Future<void> _muatDataAwal() async {
    await Future.wait([_ambilKategori(), _ambilItems()]);
  }

  /// [BACA DATA] Mengambil seluruh daftar kategori dari API publik (`GET /public/categories?per_page=100`).
  Future<void> _ambilKategori() async {
    try {
      final respon = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/public/categories?per_page=100'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (respon.statusCode == 200) {
        final body = json.decode(respon.body) as Map<String, dynamic>;
        setState(() {
          _daftarKategori = (body['data'] as List<dynamic>?) ?? [];
        });
      }
    } catch (_) {
      // Kategori opsional jika jaringan lambat; daftar item tetap dapat dimuat
    }
  }

  /// [BACA DATA] Mengambil daftar peralatan dari API publik (`GET /public/items`) sesuai kata kunci & filter kategori.
  Future<void> _ambilItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final queryParams = <String, String>{'per_page': '100'};
      final kataKunci = _cSearch.text.trim();
      if (kataKunci.isNotEmpty) {
        queryParams['search'] = kataKunci;
      }
      if (_kategoriTerpilihId != null) {
        queryParams['category_id'] = _kategoriTerpilihId.toString();
      }

      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/public/items',
      ).replace(queryParameters: queryParams);

      final respon = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (respon.statusCode == 200) {
        final body = json.decode(respon.body) as Map<String, dynamic>;
        final hasil = (body['data'] as List<dynamic>?) ?? [];
        setState(() {
          _daftarItems = hasil;
          if (kataKunci.isEmpty && _kategoriTerpilihId == null) {
            _daftarSemuaItems = hasil;
          }
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage =
              'Gagal memuat katalog peralatan (HTTP ${respon.statusCode}).';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
        _isLoading = false;
      });
    }
  }

  /// Menghapus kata kunci pencarian dan filter kategori, lalu memuat ulang seluruh katalog.
  void _resetFilter() {
    _cSearch.clear();
    setState(() {
      _kategoriTerpilihId = null;
    });
    _ambilItems();
  }

  /// Membuka halaman Form Peminjaman (UC-02); jika pengajuan sukses, katalog otomatis di-refresh.
  Future<void> _bukaFormPinjam([Map<String, dynamic>? barang]) async {
    final berhasil = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FormPeminjamanScreen(
          barangAwal: barang,
          daftarSemuaBarang: _daftarSemuaItems.isNotEmpty
              ? _daftarSemuaItems
              : _daftarItems,
        ),
      ),
    );
    if (berhasil == true) {
      _ambilItems();
    }
  }

  /// Membuka halaman Detail Peralatan; jika dari sana lanjut pinjam dan sukses, katalog ikut di-refresh.
  Future<void> _bukaDetailBarang(Map<String, dynamic> item) async {
    final perluRefresh = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DetailItemScreen(
          item: item,
          daftarSemuaBarang: _daftarSemuaItems.isNotEmpty
              ? _daftarSemuaItems
              : _daftarItems,
        ),
      ),
    );
    if (perluRefresh == true) {
      _ambilItems();
    }
  }

  /// Menentukan ikon Material yang sesuai dengan kode kategori alat (CAM, AUD, LGT, BRD, IT).
  IconData _ikonKategori(String? kodeKategori) {
    switch (kodeKategori) {
      case 'CAM':
        return Icons.videocam_rounded;
      case 'AUD':
        return Icons.mic_rounded;
      case 'LGT':
        return Icons.lightbulb_rounded;
      case 'BRD':
        return Icons.podcasts_rounded;
      case 'IT':
        return Icons.laptop_mac_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  /// Menentukan warna aksen kartu berdasarkan kode kategori alat agar mudah dibedakan secara visual.
  Color _warnaKategori(String? kodeKategori) {
    switch (kodeKategori) {
      case 'CAM':
        return const Color(0xFF4F46E5);
      case 'AUD':
        return const Color(0xFF10B981);
      case 'LGT':
        return const Color(0xFFF59E0B);
      case 'BRD':
        return const Color(0xFFF43F5E);
      case 'IT':
        return const Color(0xFF0EA5E9);
      default:
        return const Color(0xFF64748B);
    }
  }

  /// Membangun struktur halaman Katalog: AppBar + tombol Portal Staf, toolbar cari/filter, grid barang, dan tombol melayang pinjam.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'INVENIO - Katalog Alat',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        backgroundColor: const Color(0xFF4F46E5),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // Tombol penghubung ke Portal Staf Admin
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginAdminScreen()),
              );
            },
            icon: const Icon(
              Icons.admin_panel_settings,
              color: Colors.white,
              size: 19,
            ),
            label: const Text(
              'Portal Staf',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Toolbar Pencarian & Filter Kategori
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cSearch,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _ambilItems(),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Cari nama atau kode alat...',
                          hintStyle: const TextStyle(fontSize: 13.5),
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _cSearch.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    _cSearch.clear();
                                    _ambilItems();
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 42,
                      child: ElevatedButton(
                        onPressed: _ambilItems,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4F46E5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Cari',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: _kategoriTerpilihId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                        hint: const Text(
                          'Semua Kategori',
                          style: TextStyle(fontSize: 13),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text(
                              'Semua Kategori',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                          ..._daftarKategori.map((cat) {
                            final id = _toInt(cat['id']);
                            final nama = cat['nama']?.toString() ?? '-';
                            final kode = cat['kode']?.toString() ?? '-';
                            return DropdownMenuItem<int?>(
                              value: id,
                              child: Text(
                                '$nama ($kode)',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }),
                        ],
                        onChanged: (val) {
                          setState(() {
                            _kategoriTerpilihId = val;
                          });
                          _ambilItems();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      onPressed: _resetFilter,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      tooltip: 'Reset Filter',
                      style: IconButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Daftar Katalog Alat
          Expanded(child: _buildKonten()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bukaFormPinjam(),
        backgroundColor: const Color(0xFF4F46E5),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text(
          'Ajukan Pinjam',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  /// Menampilkan isi utama katalog sesuai kondisi: loading, error jaringan, kosong, atau GridView daftar alat.
  Widget _buildKonten() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFF4F46E5)),
            SizedBox(height: 12),
            Text(
              'Memuat katalog peralatan...',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 56,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF475569), fontSize: 13.5),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _muatDataAwal,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_daftarItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.inbox_outlined,
                size: 60,
                color: Color(0xFFCBD5E1),
              ),
              const SizedBox(height: 12),
              const Text(
                'Peralatan tidak ditemukan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tidak ada barang yang cocok dengan kata kunci atau kategori yang dipilih.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _resetFilter,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Reset Filter'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4F46E5),
                  side: const BorderSide(color: Color(0xFF4F46E5)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final lebarLayar = MediaQuery.of(context).size.width; // Baca lebar layar perangkat
    final jumlahKolom = lebarLayar >= 720 ? 3 : 2; // 3 kolom di tablet (>=720), 2 kolom di HP

    return RefreshIndicator(
      onRefresh: _ambilItems,
      color: const Color(0xFF4F46E5),
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: jumlahKolom,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 252,
        ),
        itemCount: _daftarItems.length,
        itemBuilder: (context, index) {
          final item = _daftarItems[index] as Map<String, dynamic>;
          return _buildKartuAlat(item);
        },
      ),
    );
  }

  /// Membangun tampilan 1 kartu peralatan pada GridView (ikon, status, kode, nama, lokasi, stok, & tombol pinjam).
  Widget _buildKartuAlat(Map<String, dynamic> item) {
    final kode = item['kode']?.toString() ?? '-'; // Kode inventaris alat
    final nama = item['nama']?.toString() ?? '-'; // Nama peralatan
    final lokasi = item['lokasi']?.toString() ?? 'Gudang Utama'; // Lokasi penyimpanan rak
    final kondisi = item['kondisi']?.toString() ?? 'baik'; // Kondisi fisik ('baik' / selainnya)
    final status = item['status']?.toString() ?? 'tersedia'; // Status ketersediaan alat

    final kategoriObj = item['category'] as Map<String, dynamic>?; // Objek relasi kategori dari API
    final kodeKategori = kategoriObj?['kode']?.toString(); // Kode kategori (CAM/AUD/LGT/BRD/IT)
    final namaKategori =
        kategoriObj?['nama']?.toString() ??
        item['kategori_nama']?.toString() ??
        '-';

    final stokTersedia = _toInt(item['stok_tersedia']); // Sisa unit siap dipinjam
    final totalStok = _toInt(item['total_stok']); // Total seluruh unit aset
    final warnaIkon = _warnaKategori(kodeKategori); // Warna aksen sesuai kategori
    final bisaPinjam = stokTersedia > 0; // Penentu tombol pinjam aktif/nonaktif

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _bukaDetailBarang(item),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Baris atas: Ikon Kategori & Pill Status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: warnaIkon.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      _ikonKategori(kodeKategori),
                      color: warnaIkon,
                      size: 19,
                    ),
                  ),
                  _buildStatusBadge(status),
                ],
              ),
              const SizedBox(height: 8),

              // Kode Alat
              Text(
                kode,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF4F46E5),
                ),
              ),
              const SizedBox(height: 3),

              // Nama Alat
              Text(
                nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),

              // Kategori
              Text(
                namaKategori,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                ),
              ),

              const Spacer(),

              // Lokasi & Kondisi
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 12,
                    color: Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      lokasi,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),

              // Sisa Stok & Kondisi
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Stok: $stokTersedia/$totalStok',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: bisaPinjam
                          ? const Color(0xFF047857)
                          : const Color(0xFFDC2626),
                    ),
                  ),
                  Text(
                    kondisi == 'baik' ? 'Baik' : 'Servis',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: kondisi == 'baik'
                          ? const Color(0xFF047857)
                          : const Color(0xFFD97706),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Tombol Cepat Ajukan Pinjaman
              SizedBox(
                width: double.infinity,
                height: 32,
                child: ElevatedButton(
                  onPressed: bisaPinjam ? () => _bukaFormPinjam(item) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE2E8F0),
                    disabledForegroundColor: const Color(0xFF94A3B8),
                    padding: EdgeInsets.zero,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    bisaPinjam ? 'Ajukan Pinjaman' : 'Stok Habis',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Membuat badge pill status ketersediaan barang (`Tersedia`, `Dipinjam`, atau `Perbaikan`).
  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    String label;

    switch (status) {
      case 'tersedia':
        bg = const Color(0xFFECFDF5);
        fg = const Color(0xFF047857);
        label = 'Tersedia';
        break;
      case 'dipinjam':
        bg = const Color(0xFFF5F3FF);
        fg = const Color(0xFF6D28D9);
        label = 'Dipinjam';
        break;
      default:
        bg = const Color(0xFFFFF1F2);
        fg = const Color(0xFFBE123C);
        label = 'Perbaikan';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }
}
