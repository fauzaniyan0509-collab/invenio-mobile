import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/api_config.dart';

/// Halaman Kelola Kategori (khusus staf `admin` & `petugas`):
/// Menyediakan baca daftar kategori (`GET`), tambah kategori (`POST`), dan hapus kategori via API (`DELETE`).
class KategoriAdminScreen extends StatefulWidget {
  const KategoriAdminScreen({super.key});

  @override
  State<KategoriAdminScreen> createState() => _KategoriAdminScreenState();
}

/// State pengelola daftar kategori dari API, dialog tambah kategori, dan aksi `http.delete`.
class _KategoriAdminScreenState extends State<KategoriAdminScreen> {
  String _token = ''; // Bearer Token Sanctum dari SharedPreferences
  List<dynamic> _categories = []; // Daftar kategori dari API
  bool _isLoading = true; // Status loading fetch kategori
  String? _errorMessage; // Pesan error jika gagal ambil data

  /// Memuat token sesi staf lalu mengambil daftar kategori terbaru dari API.
  @override
  void initState() {
    super.initState();
    _initAndFetchCategories();
  }

  /// Membaca `auth_token` dari `SharedPreferences` kemudian memanggil `_fetchCategories()`.
  Future<void> _initAndFetchCategories() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token') ?? '';
    await _fetchCategories();
  }

  /// [BACA DATA] Mengambil daftar kategori beserta jumlah barang (`total_barang`) dari `GET /public/categories`.
  Future<void> _fetchCategories() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/public/categories?per_page=100'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _categories = (body['data'] as List<dynamic>?) ?? [];
          _isLoading = false;
        });
      } else {
        throw Exception(
          'Gagal memuat daftar kategori (Kode: ${response.statusCode}).',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  /// Menampilkan dialog tambah kategori baru lalu mengirim `POST /categories` dengan Bearer Token.
  Future<void> _showAddCategoryDialog() async {
    final namaController = TextEditingController(); // Input nama kategori
    final kodeController = TextEditingController(); // Input kode singkat kategori
    final formKey = GlobalKey<FormState>(); // Kunci validasi dialog tambah

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Kategori Baru'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: namaController,
                decoration: const InputDecoration(
                  labelText: 'Nama Kategori',
                  hintText: 'Contoh: Drone & Aerial',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Nama kategori wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: kodeController,
                textCapitalization: TextCapitalization.characters,
                maxLength: 10,
                decoration: const InputDecoration(
                  labelText: 'Kode Kategori (maks. 10 huruf)',
                  hintText: 'Contoh: DRN',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Kode kategori wajib diisi';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      namaController.dispose();
      kodeController.dispose();
      return;
    }

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/categories'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_token',
            },
            body: jsonEncode({
              'nama': namaController.text.trim(),
              'kode': kodeController.text.trim().toUpperCase(),
            }),
          )
          .timeout(const Duration(seconds: 30));

      final body = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 201 || response.statusCode == 200) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              body['message']?.toString() ?? 'Kategori berhasil ditambahkan.',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchCategories();
      } else {
        // Ambil pesan validasi spesifik Laravel (HTTP 422) jika tersedia
        final errors = body['errors'];
        String msg = body['message']?.toString() ?? 'Gagal menambah kategori.';
        if (errors is Map && errors.isNotEmpty) {
          final firstVal = errors.values.first;
          if (firstVal is List && firstVal.isNotEmpty) {
            msg = firstVal.first.toString();
          }
        }
        throw Exception(msg);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      namaController.dispose();
      kodeController.dispose();
    }
  }

  /// Menampilkan konfirmasi hapus lalu memanggil API `DELETE /categories/{id}` dengan Bearer Token.
  Future<void> _deleteCategory(int id, String nama, int totalBarang) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Kategori'),
        content: Text(
          totalBarang > 0
              ? 'Kategori "$nama" masih dipakai oleh $totalBarang alat. Server akan menolak penghapusan jika masih terkait barang.\n\nTetap coba hapus?'
              : 'Yakin ingin menghapus kategori "$nama" secara permanen dari server?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final response = await http
          .delete(
            Uri.parse('${ApiConfig.baseUrl}/categories/$id'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $_token',
            },
          )
          .timeout(const Duration(seconds: 30));

      final Map<String, dynamic> body = response.body.isNotEmpty
          ? (jsonDecode(response.body) as Map<String, dynamic>)
          : {};

      if (response.statusCode == 200 || response.statusCode == 204) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              body['message']?.toString() ?? 'Kategori "$nama" berhasil dihapus.',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchCategories();
      } else {
        throw Exception(
          body['message']?.toString() ??
              'Gagal menghapus kategori (Kode: ${response.statusCode}).',
        );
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

  /// Membangun tampilan daftar kategori beserta tombol tambah (+) dan tombol hapus (`DELETE`) per kategori.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Kategori'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh Kategori',
            icon: const Icon(Icons.refresh),
            onPressed: _fetchCategories,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCategoryDialog,
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Kategori'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_errorMessage!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _fetchCategories,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _categories.isEmpty
                  ? const Center(child: Text('Belum ada data kategori.'))
                  : RefreshIndicator(
                      onRefresh: _fetchCategories,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                        itemCount: _categories.length,
                        itemBuilder: (context, index) {
                          final cat = _categories[index] as Map<String, dynamic>; // Data 1 kategori
                          final int id = int.tryParse(cat['id']?.toString() ?? '') ?? 0; // ID kategori
                          final String nama = (cat['nama'] ?? '-').toString(); // Nama kategori
                          final String kode = (cat['kode'] ?? '-').toString(); // Kode kategori
                          final int totalBarang =
                              int.tryParse(cat['total_barang']?.toString() ?? '') ?? 0; // Jumlah alat terkait

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            elevation: 1.5,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.indigo.shade50,
                                child: Text(
                                  kode,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.indigo,
                                  ),
                                ),
                              ),
                              title: Text(
                                nama,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text('Dipakai oleh $totalBarang alat'),
                              trailing: IconButton(
                                tooltip: 'Hapus Kategori',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () =>
                                    _deleteCategory(id, nama, totalBarang),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
