import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import '../../config/api_config.dart';

/// Halaman Formulir Pengajuan Peminjaman Guest (UC-02):
/// Memungkinkan kru TV mengajukan peminjaman multi-alat (maks. 5 jenis) tanpa login,
/// lengkap dengan validasi tanggal, CAPTCHA matematika SVG, penanganan error 422, dan dialog kode TRX.
class FormPeminjamanScreen extends StatefulWidget {
  final Map<String, dynamic>? barangAwal; // Barang awal terpilih jika dibuka dari kartu/detail
  final List<dynamic> daftarSemuaBarang; // Cache daftar barang dari katalog (hindari fetch ulang)

  const FormPeminjamanScreen({
    super.key,
    this.barangAwal,
    this.daftarSemuaBarang = const [],
  });

  @override
  State<FormPeminjamanScreen> createState() => _FormPeminjamanScreenState();
}

/// State pengelola input form peminjaman, validasi multi-alat, CAPTCHA SVG, dan submit ke API Laravel.
class _FormPeminjamanScreenState extends State<FormPeminjamanScreen> {
  final _formKey = GlobalKey<FormState>(); // Kunci validasi seluruh input form

  static const int _maksJenisAlat = 5; // Maksimal 5 jenis alat per pengajuan

  final TextEditingController _cNip = TextEditingController(); // Input NIP peminjam
  final TextEditingController _cNama = TextEditingController(); // Input nama peminjam
  final TextEditingController _cKeperluan = TextEditingController(); // Input keperluan pinjam
  final TextEditingController _cCatatan = TextEditingController(); // Input catatan (opsional)
  final TextEditingController _cCaptcha = TextEditingController(); // Input jawaban CAPTCHA

  final List<String> _opsiDivisi = const [ // Pilihan dropdown divisi peminjam
    'Tim Liputan News',
    'Tim Produksi Program & Talkshow',
    'Studio & Master Control (MCR)',
    'Departemen Teknik & Transmisi',
    'Dokumentasi & Creative Lab',
    'Divisi Lainnya',
  ];

  late String _divisiTerpilih; // Divisi yang dipilih di dropdown
  late DateTime _tanggalPinjam; // Tanggal mulai pinjam
  late DateTime _batasKembali; // Tanggal batas pengembalian

  List<dynamic> _daftarBarang = []; // Daftar barang untuk dropdown alat
  bool _isLoadingBarang = false; // Status loading fetch barang cadangan
  bool _isSubmitting = false; // Status loading saat kirim pengajuan

  final List<Map<String, dynamic>> _barisAlat = []; // Daftar item pinjam: {item_id, jumlah}

  Map<String, String> _serverErrors = {}; // Error validasi per field (HTTP 422)
  String? _errorUmum; // Pesan error umum dari server

  String _captchaToken = ''; // Token unik CAPTCHA dari server
  Uint8List? _captchaSvgBytes; // Gambar biner SVG soal CAPTCHA
  bool _isCaptchaLoading = false; // Status loading muat ulang CAPTCHA
  String? _captchaFetchError; // Pesan error jika gagal ambil CAPTCHA

  /// Inisialisasi tanggal default (hari ini s/d +2 hari), item awal terpilih, dan muat CAPTCHA.
  @override
  void initState() {
    super.initState();
    _divisiTerpilih = _opsiDivisi.first;
    final now = DateTime.now();
    _tanggalPinjam = DateTime(now.year, now.month, now.day);
    _batasKembali = _tanggalPinjam.add(const Duration(days: 2));

    _daftarBarang = List<dynamic>.from(widget.daftarSemuaBarang);

    if (widget.barangAwal != null &&
        _toInt(widget.barangAwal!['stok_tersedia']) > 0) {
      _barisAlat.add({
        'item_id': _toInt(widget.barangAwal!['id']),
        'jumlah': 1,
      });
    } else {
      _barisAlat.add({'item_id': null, 'jumlah': 1});
    }

    if (_daftarBarang.isEmpty) {
      _ambilDaftarBarang();
    }
    _ambilCaptcha();
  }

  /// Membersihkan seluruh TextEditingController saat halaman ditutup.
  @override
  void dispose() {
    _cNip.dispose();
    _cNama.dispose();
    _cKeperluan.dispose();
    _cCatatan.dispose();
    _cCaptcha.dispose();
    super.dispose();
  }

  /// Mengubah nilai dinamis menjadi angka integer dengan nilai fallback jika kosong/tidak valid.
  int _toInt(dynamic val, [int fallback = 0]) {
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '') ?? fallback;
  }

  /// Mengubah DateTime menjadi format string `YYYY-MM-DD` sesuai validasi Back-End Laravel.
  String _formatTanggalApi(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Mengubah DateTime menjadi format tanggal yang mudah dibaca user (contoh: `14 Des 2026`).
  String _formatTanggalTampil(DateTime dt) {
    const namaBulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${dt.day} ${namaBulan[dt.month - 1]} ${dt.year}';
  }

  /// [BACA DATA] Mengambil soal CAPTCHA matematika SVG dan `captcha_token` dari `GET /public/captcha`,
  /// lalu men-decode base64-nya menjadi bytes untuk ditampilkan oleh `SvgPicture.memory`.
  Future<void> _ambilCaptcha() async {
    setState(() {
      _isCaptchaLoading = true;
      _captchaFetchError = null;
      _cCaptcha.clear();
    });

    try {
      final respon = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/public/captcha'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (respon.statusCode == 200) {
        final body = json.decode(respon.body) as Map<String, dynamic>;
        final data = (body['data'] as Map<String, dynamic>?) ?? {};
        final token = data['captcha_token']?.toString() ?? '';
        var imageUri = data['captcha_image']?.toString() ?? '';
        if (imageUri.contains(',')) {
          imageUri = imageUri.split(',').last;
        }
        final svgBytes = base64Decode(imageUri);

        setState(() {
          _captchaToken = token;
          _captchaSvgBytes = svgBytes;
          _serverErrors.remove('captcha_token');
          _serverErrors.remove('captcha_answer');
        });
      } else {
        setState(() {
          _captchaToken = '';
          _captchaSvgBytes = null;
          _captchaFetchError =
              'Gagal memuat gambar verifikasi (${respon.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _captchaToken = '';
        _captchaSvgBytes = null;
        _captchaFetchError = 'Gagal memuat gambar verifikasi. Klik muat ulang.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCaptchaLoading = false;
        });
      }
    }
  }

  /// [BACA DATA] Mengambil daftar seluruh alat (`GET /public/items?per_page=100`) jika form dibuka tanpa daftar awal.
  Future<void> _ambilDaftarBarang() async {
    setState(() {
      _isLoadingBarang = true;
    });

    try {
      final respon = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/public/items?per_page=100'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      if (respon.statusCode == 200) {
        final body = json.decode(respon.body) as Map<String, dynamic>;
        setState(() {
          _daftarBarang = (body['data'] as List<dynamic>?) ?? [];
        });
      }
    } catch (_) {
      // Abaikan jika gagal diam-diam; tetap bisa pakai barangAwal
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingBarang = false;
        });
      }
    }
  }

  /// Mencari data detail barang berdasarkan `item_id` dari daftar barang yang tersedia.
  Map<String, dynamic>? _cariBarangById(int? itemId) {
    if (itemId == null) return null;
    for (final barang in _daftarBarang) {
      if (_toInt(barang['id']) == itemId) {
        return barang as Map<String, dynamic>;
      }
    }
    if (widget.barangAwal != null &&
        _toInt(widget.barangAwal!['id']) == itemId) {
      return widget.barangAwal;
    }
    return null;
  }

  /// Mengambil batas maksimum stok tersedia untuk suatu barang agar jumlah pinjam tidak melebihi stok.
  int _maksStokBarang(int? itemId) {
    final barang = _cariBarangById(itemId);
    if (barang == null) return 1;
    final stok = _toInt(barang['stok_tersedia']);
    return stok > 0 ? stok : 1;
  }

  /// Menyaring opsi dropdown barang per baris agar stok habis atau barang yang sudah dipilih baris lain tidak muncul ganda.
  List<Map<String, dynamic>> _opsiBarangUntukBaris(int indexBaris) {
    final idTerpilihDiBarisLain = <int>{};
    for (int i = 0; i < _barisAlat.length; i++) {
      if (i == indexBaris) continue;
      final id = _barisAlat[i]['item_id'] as int?;
      if (id != null) idTerpilihDiBarisLain.add(id);
    }

    final hasil = <Map<String, dynamic>>[];
    for (final raw in _daftarBarang) {
      final barang = raw as Map<String, dynamic>;
      final id = _toInt(barang['id']);
      final stok = _toInt(barang['stok_tersedia']);
      final sedangDipilihBarisIni = _barisAlat[indexBaris]['item_id'] == id;

      if ((stok > 0 && !idTerpilihDiBarisLain.contains(id)) ||
          sedangDipilihBarisIni) {
        hasil.add(barang);
      }
    }

    // Pastikan barangAwal tetap tersedia di dropdown meski daftar utama belum selesai dimuat
    if (widget.barangAwal != null) {
      final awalId = _toInt(widget.barangAwal!['id']);
      final sudahAda = hasil.any((b) => _toInt(b['id']) == awalId);
      if (!sudahAda && !idTerpilihDiBarisLain.contains(awalId)) {
        hasil.insert(0, widget.barangAwal!);
      }
    }

    return hasil;
  }

  /// Mengecek apakah user masih boleh menambah baris alat (maksimal 5 jenis alat sesuai aturan Back-End).
  bool get _bisaTambahBaris {
    if (_barisAlat.length >= _maksJenisAlat) return false;
    final jumlahTersedia = _daftarBarang
        .where((b) => _toInt(b['stok_tersedia']) > 0)
        .length;
    if (jumlahTersedia == 0) return true;
    return _barisAlat.length < jumlahTersedia;
  }

  /// Menambahkan satu baris pilihan alat baru pada daftar multi-alat.
  void _tambahBarisAlat() {
    setState(() {
      _serverErrors.removeWhere((k, _) => k == 'items' || k.startsWith('items.'));
      _barisAlat.add({'item_id': null, 'jumlah': 1});
    });
  }

  /// Menghapus baris alat pada indeks tertentu (minimal harus tersisa 1 baris alat).
  void _hapusBarisAlat(int index) {
    if (_barisAlat.length <= 1) return;
    setState(() {
      _serverErrors.removeWhere((k, _) => k == 'items' || k.startsWith('items.'));
      _barisAlat.removeAt(index);
    });
  }

  /// Membuka pemilih tanggal (`showDatePicker`) untuk Tanggal Pinjam dan menyesuaikan Batas Kembali bila perlu.
  Future<void> _pilihTanggalPinjam() async {
    final dipilih = await showDatePicker(
      context: context,
      initialDate: _tanggalPinjam,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (dipilih != null) {
      setState(() {
        _tanggalPinjam = dipilih;
        if (_batasKembali.isBefore(_tanggalPinjam)) {
          _batasKembali = _tanggalPinjam;
        }
        _serverErrors.remove('tanggal_pinjam');
        _serverErrors.remove('batas_kembali');
      });
    }
  }

  /// Membuka pemilih tanggal (`showDatePicker`) untuk Batas Kembali (minimal sama dengan Tanggal Pinjam).
  Future<void> _pilihBatasKembali() async {
    final dipilih = await showDatePicker(
      context: context,
      initialDate: _batasKembali.isBefore(_tanggalPinjam)
          ? _tanggalPinjam
          : _batasKembali,
      firstDate: _tanggalPinjam,
      lastDate: DateTime(2030),
    );
    if (dipilih != null) {
      setState(() {
        _batasKembali = dipilih;
        _serverErrors.remove('batas_kembali');
      });
    }
  }

  /// Mengisi contoh data Kru Liputan secara instan untuk mempercepat uji coba atau demo presentasi.
  void _isiContohDemo() {
    setState(() {
      _cNip.text = 'TTV-2041';
      _cNama.text = 'Budi Santoso';
      _divisiTerpilih = _opsiDivisi.first;
      _cKeperluan.text = 'Liputan Breaking News di Lapangan';
      _cCatatan.text = 'Mohon sertakan baterai cadangan';
      _serverErrors = {};
      _errorUmum = null;
    });
  }

  /// Memvalidasi seluruh input + CAPTCHA, mengirim JSON ke `POST /public/loans`,
  /// menangani error validasi HTTP `422` dari Laravel, dan menampilkan dialog sukses jika `201`.
  Future<void> _kirimPermohonan() async {
    setState(() {
      _serverErrors = {};
      _errorUmum = null;
    });

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_batasKembali.isBefore(_tanggalPinjam)) {
      setState(() {
        _serverErrors['batas_kembali'] =
            'Batas kembali tidak boleh lebih awal dari tanggal pinjam.';
      });
      return;
    }

    final payloadItems = <Map<String, int>>[]; // Daftar {item_id, jumlah} siap kirim ke API
    for (int i = 0; i < _barisAlat.length; i++) {
      final itemId = _barisAlat[i]['item_id'] as int?; // ID barang terpilih di baris ke-i
      final jumlah = _toInt(_barisAlat[i]['jumlah'], 1); // Jumlah unit yang diajukan

      if (itemId == null) {
        setState(() {
          _errorUmum = 'Silakan pilih peralatan untuk Alat #${i + 1}.';
        });
        return;
      }

      final maks = _maksStokBarang(itemId); // Cek batas stok terbaru barang tersebut
      if (jumlah < 1 || jumlah > maks) {
        setState(() {
          _errorUmum =
              'Jumlah unit Alat #${i + 1} harus antara 1 sampai $maks unit.';
        });
        return;
      }

      payloadItems.add({'item_id': itemId, 'jumlah': jumlah});
    }

    if (_captchaToken.isEmpty) {
      setState(() {
        _errorUmum =
            'Kode verifikasi belum dimuat. Klik muat ulang pada gambar CAPTCHA.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final payload = { // Body JSON lengkap sesuai endpoint POST /public/loans
        'nip': _cNip.text.trim(),
        'nama': _cNama.text.trim(),
        'divisi': _divisiTerpilih,
        'keperluan': _cKeperluan.text.trim(),
        'tanggal_pinjam': _formatTanggalApi(_tanggalPinjam),
        'batas_kembali': _formatTanggalApi(_batasKembali),
        'items': payloadItems,
        'catatan': _cCatatan.text.trim().isEmpty ? null : _cCatatan.text.trim(),
        'captcha_token': _captchaToken,
        'captcha_answer': _cCaptcha.text.trim(),
      };

      final respon = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/public/loans'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode(payload),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      final body = json.decode(respon.body) as Map<String, dynamic>;

      if (respon.statusCode == 201 || respon.statusCode == 200) {
        final data = (body['data'] as Map<String, dynamic>?) ?? {};
        final kodeTransaksi = data['kode_transaksi']?.toString() ?? '-'; // Kode TRX dari server
        await _tampilkanDialogSukses(kodeTransaksi, data);
      } else if (respon.statusCode == 422) {
        // Petakan error validasi Laravel (Map<field, List<String>>) ke Map<field, String>
        final rawErrors = (body['errors'] as Map<String, dynamic>?) ?? {};
        final parsedErrors = <String, String>{};
        rawErrors.forEach((key, value) {
          if (value is List && value.isNotEmpty) {
            parsedErrors[key] = value.first.toString();
          } else if (value != null) {
            parsedErrors[key] = value.toString();
          }
        });

        setState(() {
          _serverErrors = parsedErrors;
          _errorUmum = parsedErrors['items'] ??
              (parsedErrors.isNotEmpty
                  ? parsedErrors.values.join('\n')
                  : body['message']?.toString() ??
                        'Data pengajuan tidak valid. Periksa kembali isian Anda.');
        });

        if (parsedErrors.containsKey('captcha_answer') ||
            parsedErrors.containsKey('captcha_token')) {
          _ambilCaptcha();
        }
      } else {
        setState(() {
          _errorUmum =
              body['message']?.toString() ??
              'Gagal mengirim pengajuan (${respon.statusCode}).';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorUmum = 'Tidak dapat terhubung ke server. Periksa koneksi internet.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  /// Menampilkan dialog konfirmasi sukses berisi Kode Transaksi (`TRX-YYMMDD-NNN`) lalu kembali ke Katalog.
  Future<void> _tampilkanDialogSukses(
    String kodeTransaksi,
    Map<String, dynamic> data,
  ) async {
    final namaPeminjam = data['peminjam_nama']?.toString() ?? _cNama.text.trim();
    final nipPeminjam = data['peminjam_nip']?.toString() ?? _cNip.text.trim();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          icon: const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF10B981),
            size: 56,
          ),
          title: const Text(
            'Permohonan Diajukan!',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Pengajuan berhasil tercatat dengan status DIAJUKAN (stok fisik belum terpotong).',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFC7D2FE)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Kode Transaksi',
                      style: TextStyle(fontSize: 11, color: Color(0xFF4F46E5)),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      kodeTransaksi,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF312E81),
                      ),
                    ),
                    const Divider(height: 16),
                    Text(
                      '$namaPeminjam ($nipPeminjam)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Tunjukkan kode transaksi ini ke Admin Kantor untuk persetujuan sebelum pengambilan alat di gudang.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Kembali ke Katalog',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    Navigator.pop(context, true);
  }

  /// Membangun tampilan formulir peminjaman: Data Peminjam, Jadwal, Daftar Multi-Alat, Verifikasi CAPTCHA, dan tombol Submit.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Form Pengajuan Pinjam'),
        backgroundColor: const Color(0xFF4F46E5),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Banner Demo Cepat
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFC7D2FE)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lightbulb_outline,
                    color: Color(0xFF4F46E5),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Pengajuan tanpa login untuk Kru TV / Tamu.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF312E81),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isiContohDemo,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Isi Contoh',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF4F46E5),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_errorUmum != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorUmum!,
                        style: const TextStyle(
                          color: Color(0xFFB91C1C),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Bagian 1: Identitas Kru
            _buildSectionCard(
              judul: 'Identitas Peminjam (Kru)',
              child: Column(
                children: [
                  TextFormField(
                    controller: _cNip,
                    decoration: InputDecoration(
                      labelText: 'NIP / ID Karyawan *',
                      hintText: 'Contoh: TTV-2041',
                      border: const OutlineInputBorder(),
                      errorText: _serverErrors['nip'],
                    ),
                    onChanged: (_) => _serverErrors.remove('nip'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'NIP wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _cNama,
                    decoration: InputDecoration(
                      labelText: 'Nama Lengkap Kru *',
                      hintText: 'Contoh: Budi Santoso',
                      border: const OutlineInputBorder(),
                      errorText: _serverErrors['nama'],
                    ),
                    onChanged: (_) => _serverErrors.remove('nama'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Nama peminjam wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _divisiTerpilih,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Divisi / Unit Kerja *',
                      border: const OutlineInputBorder(),
                      errorText: _serverErrors['divisi'],
                    ),
                    items: _opsiDivisi
                        .map(
                          (d) => DropdownMenuItem<String>(
                            value: d,
                            child: Text(d, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _divisiTerpilih = val;
                          _serverErrors.remove('divisi');
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _cKeperluan,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Keperluan Program / Liputan *',
                      hintText: 'Contoh: Liputan Berita Lapangan',
                      border: const OutlineInputBorder(),
                      errorText: _serverErrors['keperluan'],
                    ),
                    onChanged: (_) => _serverErrors.remove('keperluan'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Keperluan peminjaman wajib diisi'
                        : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Bagian 2: Jadwal Peminjaman
            _buildSectionCard(
              judul: 'Jadwal Peminjaman',
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _pilihTanggalPinjam,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Tanggal Pinjam *',
                          border: const OutlineInputBorder(),
                          suffixIcon: const Icon(Icons.calendar_today, size: 18),
                          errorText: _serverErrors['tanggal_pinjam'],
                        ),
                        child: Text(
                          _formatTanggalTampil(_tanggalPinjam),
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: _pilihBatasKembali,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Batas Kembali *',
                          border: const OutlineInputBorder(),
                          suffixIcon: const Icon(Icons.event, size: 18),
                          errorText: _serverErrors['batas_kembali'],
                        ),
                        child: Text(
                          _formatTanggalTampil(_batasKembali),
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Bagian 3: Daftar Peralatan Multi-Alat
            _buildSectionCard(
              judul: 'Daftar Peralatan Dipinjam',
              aksiHeader: TextButton.icon(
                onPressed: _bisaTambahBaris ? _tambahBarisAlat : null,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Tambah Alat'),
              ),
              child: Column(
                children: [
                  if (_isLoadingBarang)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  for (int i = 0; i < _barisAlat.length; i++) ...[
                    _buildBarisAlatCard(i),
                    if (i < _barisAlat.length - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Bagian 4: Catatan Opsional
            _buildSectionCard(
              judul: 'Catatan Tambahan (Opsional)',
              child: TextFormField(
                controller: _cCatatan,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Misal: Sertakan baterai cadangan & kabel XLR',
                  border: const OutlineInputBorder(),
                  errorText: _serverErrors['catatan'],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Bagian 5: Verifikasi Bukan Robot (CAPTCHA Matematika SVG)
            _buildSectionCard(
              judul: 'Verifikasi Bukan Robot *',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 210),
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          alignment: Alignment.center,
                          child: _isCaptchaLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : _captchaSvgBytes != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(7),
                                  child: SvgPicture.memory(
                                    _captchaSvgBytes!,
                                    width: 210,
                                    height: 60,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    _captchaFetchError ??
                                        'Gagal memuat CAPTCHA',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFFDC2626),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        onPressed: _isCaptchaLoading ? null : _ambilCaptcha,
                        icon: const Icon(Icons.refresh_rounded),
                        tooltip: 'Ganti soal CAPTCHA',
                        style: IconButton.styleFrom(
                          fixedSize: const Size(48, 60),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cCaptcha,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Hasil Hitungan *',
                      hintText: 'Ketik angka hasil penjumlahan/pengurangan',
                      border: const OutlineInputBorder(),
                      errorText:
                          _serverErrors['captcha_answer'] ??
                          _serverErrors['captcha_token'],
                    ),
                    onChanged: (_) {
                      _serverErrors.remove('captcha_answer');
                      _serverErrors.remove('captcha_token');
                    },
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Jawaban verifikasi wajib diisi'
                        : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _kirimPermohonan,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _isSubmitting ? 'Mengirim Permohonan...' : 'Ajukan Permohonan',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// Membangun kartu 1 baris pilihan peralatan (dropdown alat, pengatur jumlah +/-, dan tombol hapus baris).
  Widget _buildBarisAlatCard(int index) {
    final baris = _barisAlat[index]; // Data state baris ke-index ({item_id, jumlah})
    final itemId = baris['item_id'] as int?; // ID barang yang dipilih pada baris ini
    final jumlah = _toInt(baris['jumlah'], 1); // Jumlah unit yang akan dipinjam
    final maks = _maksStokBarang(itemId); // Batas maksimal sesuai stok tersedia barang
    final daftarOpsi = _opsiBarangUntukBaris(index); // Opsi barang bebas duplikasi baris lain

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Alat #${index + 1}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: Color(0xFF475569),
                ),
              ),
              if (_barisAlat.length > 1)
                IconButton(
                  onPressed: () => _hapusBarisAlat(index),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFEF4444),
                    size: 20,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Hapus baris alat',
                ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: daftarOpsi.any((b) => _toInt(b['id']) == itemId)
                ? itemId
                : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Pilih Peralatan *',
              filled: true,
              fillColor: Colors.white,
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              errorText: _serverErrors['items.$index.item_id'],
            ),
            items: daftarOpsi.map((b) {
              final id = _toInt(b['id']);
              final kode = b['kode']?.toString() ?? '-';
              final nama = b['nama']?.toString() ?? '-';
              final sisa = _toInt(b['stok_tersedia']);
              return DropdownMenuItem<int>(
                value: id,
                child: Text(
                  '[$kode] $nama (Sisa: $sisa)',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              );
            }).toList(),
            onChanged: (val) {
              setState(() {
                baris['item_id'] = val;
                final maxBaru = _maksStokBarang(val);
                if (_toInt(baris['jumlah'], 1) > maxBaru) {
                  baris['jumlah'] = maxBaru;
                }
                _serverErrors.remove('items.$index.item_id');
                _serverErrors.remove('items.$index.jumlah');
              });
            },
            validator: (val) => val == null ? 'Pilih alat terlebih dahulu' : null,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Jumlah Unit',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  Text(
                    itemId == null
                        ? 'Pilih alat terlebih dahulu'
                        : 'Maksimal tersedia: $maks unit',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton.outlined(
                    onPressed: jumlah > 1
                        ? () {
                            setState(() {
                              baris['jumlah'] = jumlah - 1;
                            });
                          }
                        : null,
                    icon: const Icon(Icons.remove, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '$jumlah',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    onPressed: itemId != null && jumlah < maks
                        ? () {
                            setState(() {
                              baris['jumlah'] = jumlah + 1;
                            });
                          }
                        : null,
                    icon: const Icon(Icons.add, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
          if (_serverErrors['items.$index.jumlah'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _serverErrors['items.$index.jumlah']!,
                style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  /// Helper pembungkus card putih dengan judul bagian agar tata letak formulir konsisten dan rapi.
  Widget _buildSectionCard({
    required String judul,
    required Widget child,
    Widget? aksiHeader,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  judul,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              ?aksiHeader,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
