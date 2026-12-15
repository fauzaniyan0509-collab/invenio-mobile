import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/api_config.dart';

/// Halaman Kelola Barang (khusus staf `admin` & `petugas`):
/// Menyediakan baca daftar barang (`GET`), tambah barang (`POST /items`), edit barang (`PUT /items/{id}`), dan hapus barang (`DELETE /items/{id}`).
class BarangAdminScreen extends StatefulWidget {
  const BarangAdminScreen({super.key});

  @override
  State<BarangAdminScreen> createState() => _BarangAdminScreenState();
}

/// State pengelola daftar barang, daftar kategori dropdown, serta dialog tambah/edit/hapus barang.
class _BarangAdminScreenState extends State<BarangAdminScreen> {
  String _token = ''; // Bearer Token Sanctum dari SharedPreferences
  List<dynamic> _items = []; // Daftar barang dari API
  List<dynamic> _categories = []; // Daftar kategori untuk pilihan dropdown form
  bool _isLoading = true; // Status loading fetch barang
  String? _errorMessage; // Pesan error jika gagal ambil data

  /// Memuat token sesi staf lalu mengambil daftar kategori dan barang dari API.
  @override
  void initState() {
    super.initState();
    _initAndFetchData();
  }

  /// Membaca `auth_token` dari `SharedPreferences` kemudian memuat kategori dan barang secara paralel.
  Future<void> _initAndFetchData() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token') ?? '';
    await Future.wait([_fetchCategories(), _fetchItems()]);
  }

  /// [BACA DATA] Mengambil daftar kategori dari `GET /public/categories` untuk isi dropdown tambah/edit barang.
  Future<void> _fetchCategories() async {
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
        });
      }
    } catch (_) {}
  }

  /// [BACA DATA] Mengambil seluruh daftar barang inventaris dari `GET /public/items?per_page=100`.
  Future<void> _fetchItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/public/items?per_page=100'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _items = (body['data'] as List<dynamic>?) ?? [];
          _isLoading = false;
        });
      } else {
        throw Exception(
          'Gagal memuat daftar barang (Kode: ${response.statusCode}).',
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

  /// Menampilkan dialog form Tambah (`existingItem == null`) atau Edit (`existingItem != null`) barang ke API.
  Future<void> _showItemFormDialog({Map<String, dynamic>? existingItem}) async {
    if (_categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Daftar kategori belum siap. Silakan refresh dulu.'),
        ),
      );
      return;
    }

    final bool isEdit = existingItem != null; // Penanda mode Edit vs Tambah
    final formKey = GlobalKey<FormState>(); // Kunci validasi form dialog

    final namaController = TextEditingController(
      text: isEdit ? (existingItem['nama'] ?? '').toString() : '',
    );
    final lokasiController = TextEditingController(
      text: isEdit ? (existingItem['lokasi'] ?? '').toString() : '',
    );
    final stokController = TextEditingController(
      text: isEdit ? (existingItem['total_stok'] ?? '1').toString() : '1',
    );

    final kategoriObj = isEdit
        ? existingItem['category'] as Map<String, dynamic>?
        : null;
    int selectedCategoryId = isEdit
        ? (int.tryParse(
                (kategoriObj?['id'] ?? existingItem['category_id'] ?? '')
                    .toString(),
              ) ??
              int.parse(_categories.first['id'].toString()))
        : int.parse(_categories.first['id'].toString());
    String selectedKondisi = isEdit &&
            (existingItem['kondisi'] == 'rusak_ringan')
        ? 'rusak_ringan'
        : 'baik';

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Edit Barang' : 'Tambah Barang Baru'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: namaController,
                    decoration: const InputDecoration(
                      labelText: 'Nama Barang',
                      hintText: 'Contoh: Tripod Carbon Pro',
                      border: OutlineInputBorder(),
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Nama barang wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: selectedCategoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      border: OutlineInputBorder(),
                    ),
                    items: _categories.map((cat) {
                      final id = int.parse(cat['id'].toString());
                      return DropdownMenuItem<int>(
                        value: id,
                        child: Text(
                          '${cat['nama']} (${cat['kode']})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedCategoryId = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: stokController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Total Stok',
                      border: OutlineInputBorder(),
                    ),
                    validator: (val) {
                      final parsed = int.tryParse(val?.trim() ?? '');
                      if (parsed == null || parsed < (isEdit ? 0 : 1)) {
                        return isEdit
                            ? 'Total stok minimal 0'
                            : 'Total stok minimal 1';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: lokasiController,
                    decoration: const InputDecoration(
                      labelText: 'Lokasi Rak / Gudang',
                      hintText: 'Contoh: Gudang Utama',
                      border: OutlineInputBorder(),
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Lokasi barang wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedKondisi,
                    decoration: const InputDecoration(
                      labelText: 'Kondisi Fisik',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'baik', child: Text('Baik')),
                      DropdownMenuItem(
                        value: 'rusak_ringan',
                        child: Text('Rusak Ringan / Perlu Servis'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedKondisi = val);
                      }
                    },
                  ),
                ],
              ),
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
              child: Text(isEdit ? 'Simpan Perubahan' : 'Simpan'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) {
      namaController.dispose();
      lokasiController.dispose();
      stokController.dispose();
      return;
    }

    try {
      final payload = {
        'nama': namaController.text.trim(),
        'category_id': selectedCategoryId,
        'total_stok': int.parse(stokController.text.trim()),
        'lokasi': lokasiController.text.trim(),
        'kondisi': selectedKondisi,
      };

      final uri = isEdit
          ? Uri.parse('${ApiConfig.baseUrl}/items/${existingItem['id']}')
          : Uri.parse('${ApiConfig.baseUrl}/items');

      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_token',
      };

      final response = isEdit
          ? await http
                .put(uri, headers: headers, body: jsonEncode(payload))
                .timeout(const Duration(seconds: 30))
          : await http
                .post(uri, headers: headers, body: jsonEncode(payload))
                .timeout(const Duration(seconds: 30));

      final body = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              body['message']?.toString() ??
                  (isEdit
                      ? 'Data barang berhasil diperbarui.'
                      : 'Barang berhasil ditambahkan.'),
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchItems();
      } else {
        final errors = body['errors'];
        String msg = body['message']?.toString() ?? 'Gagal menyimpan barang.';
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
      lokasiController.dispose();
      stokController.dispose();
    }
  }

  /// Menampilkan dialog konfirmasi lalu memanggil `DELETE /items/{id}` dengan Bearer Token.
  Future<void> _deleteItem(int id, String nama) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Barang'),
        content: Text('Yakin ingin menghapus "$nama" dari inventaris?'),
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
            Uri.parse('${ApiConfig.baseUrl}/items/$id'),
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
              body['message']?.toString() ?? 'Barang "$nama" berhasil dihapus.',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        _fetchItems();
      } else {
        throw Exception(
          body['message']?.toString() ??
              'Gagal menghapus barang (Kode: ${response.statusCode}).',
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

  /// Membangun daftar barang inventaris beserta tombol Edit, Hapus (`DELETE`), dan tombol Tambah Barang.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Barang'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh Barang',
            icon: const Icon(Icons.refresh),
            onPressed: _fetchItems,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showItemFormDialog(),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Tambah Barang'),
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
                          onPressed: _fetchItems,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _items.isEmpty
                  ? const Center(child: Text('Belum ada data barang.'))
                  : RefreshIndicator(
                      onRefresh: _fetchItems,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                        itemCount: _items.length,
                        itemBuilder: (context, index) {
                          final item = _items[index] as Map<String, dynamic>; // Data 1 barang
                          final int id = int.tryParse(item['id']?.toString() ?? '') ?? 0; // ID barang
                          final String kode = (item['kode'] ?? '-').toString(); // Kode inventaris
                          final String nama = (item['nama'] ?? '-').toString(); // Nama barang
                          final String lokasi = (item['lokasi'] ?? '-').toString(); // Lokasi rak
                          final int stokTersedia =
                              int.tryParse(item['stok_tersedia']?.toString() ?? '') ?? 0;
                          final int totalStok =
                              int.tryParse(item['total_stok']?.toString() ?? '') ?? 0;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            elevation: 1.5,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ListTile(
                              title: Text(
                                nama,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '$kode • Stok: $stokTersedia/$totalStok • $lokasi',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit Barang',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      color: Colors.indigo,
                                    ),
                                    onPressed: () =>
                                        _showItemFormDialog(existingItem: item),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus Barang',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.red,
                                    ),
                                    onPressed: () => _deleteItem(id, nama),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
