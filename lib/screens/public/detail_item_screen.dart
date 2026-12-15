import 'package:flutter/material.dart';
import 'form_peminjaman_screen.dart';

/// Halaman Detail Peralatan (UC-01):
/// Menampilkan informasi lengkap 1 alat (foto/ikon, status, rincian 4 stok, lokasi rak, kondisi)
/// beserta tombol utama untuk langsung mengajukan peminjaman alat tersebut.
class DetailItemScreen extends StatelessWidget {
  final Map<String, dynamic> item; // Data JSON detail barang yang dipilih
  final List<dynamic> daftarSemuaBarang; // Cache seluruh barang untuk form pinjam

  const DetailItemScreen({
    super.key,
    required this.item,
    this.daftarSemuaBarang = const [],
  });

  /// Mengubah nilai dinamis dari JSON API menjadi angka integer dengan aman.
  int _toInt(dynamic val) {
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '') ?? 0;
  }

  /// Menentukan ikon Material yang sesuai dengan kode kategori alat.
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

  /// Menentukan warna aksen berdasarkan kode kategori alat.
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

  /// Mengembalikan label dan kombinasi warna badge untuk status (`tersedia`, `dipinjam`, `perbaikan`).
  Map<String, dynamic> _infoStatus(String status) {
    switch (status) {
      case 'tersedia':
        return {
          'label': 'Tersedia',
          'bg': const Color(0xFFECFDF5),
          'fg': const Color(0xFF047857),
          'border': const Color(0xFFA7F3D0),
        };
      case 'dipinjam':
        return {
          'label': 'Dipinjam',
          'bg': const Color(0xFFF5F3FF),
          'fg': const Color(0xFF6D28D9),
          'border': const Color(0xFFDDD6FE),
        };
      default:
        return {
          'label': 'Perbaikan',
          'bg': const Color(0xFFFFF1F2),
          'fg': const Color(0xFFBE123C),
          'border': const Color(0xFFFECDD3),
        };
    }
  }

  /// [BACA DATA] Membangun halaman detail berisi 3 kartu informasi (Header/Foto, Rincian Stok, Lokasi & Kondisi) dan tombol CTA sticky di bawah.
  @override
  Widget build(BuildContext context) {
    // Ekstrak field dasar barang dari JSON API
    final kode = item['kode']?.toString() ?? '-';
    final nama = item['nama']?.toString() ?? '-';
    final lokasi = item['lokasi']?.toString() ?? 'Gudang Utama';
    final kondisi = item['kondisi']?.toString() ?? 'baik';
    final status = item['status']?.toString() ?? 'tersedia';
    final foto = item['foto']?.toString();

    final kategoriObj = item['category'] as Map<String, dynamic>?; // Relasi objek kategori
    final kodeKategori = kategoriObj?['kode']?.toString(); // Kode kategori (CAM/AUD/dll)
    final namaKategori =
        kategoriObj?['nama']?.toString() ??
        item['kategori_nama']?.toString() ??
        '-';

    final stokTersedia = _toInt(item['stok_tersedia']); // Stok siap dipinjam
    final totalStok = _toInt(item['total_stok']); // Total aset fisik
    final stokDipinjam = _toInt(item['stok_dipinjam']); // Sedang keluar dipinjam
    final stokPerbaikan = _toInt(item['stok_perbaikan']); // Sedang diservis

    final warnaIkon = _warnaKategori(kodeKategori); // Warna aksen kategori
    final infoStatus = _infoStatus(status); // Label & warna badge status
    final bisaPinjam = stokTersedia > 0; // Aktifkan tombol jika stok > 0

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Detail Peralatan'),
        backgroundColor: const Color(0xFF4F46E5),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header Card Alat
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (foto != null && foto.trim().isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      foto,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          _buildBannerIkon(kodeKategori, warnaIkon),
                    ),
                  )
                else
                  _buildBannerIkon(kodeKategori, warnaIkon),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        kode,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: infoStatus['bg'] as Color,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: infoStatus['border'] as Color),
                      ),
                      child: Text(
                        infoStatus['label'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: infoStatus['fg'] as Color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  nama,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  namaKategori,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Informasi Stok Fisik
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ketersediaan Stok Fisik',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildStatKotak(
                      label: 'Tersedia',
                      nilai: '$stokTersedia',
                      warna: bisaPinjam
                          ? const Color(0xFF047857)
                          : const Color(0xFFDC2626),
                    ),
                    const SizedBox(width: 8),
                    _buildStatKotak(
                      label: 'Total Unit',
                      nilai: '$totalStok',
                      warna: const Color(0xFF0F172A),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildStatKotak(
                      label: 'Dipinjam',
                      nilai: '$stokDipinjam',
                      warna: const Color(0xFF6D28D9),
                    ),
                    const SizedBox(width: 8),
                    _buildStatKotak(
                      label: 'Perbaikan',
                      nilai: '$stokPerbaikan',
                      warna: const Color(0xFFBE123C),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Lokasi & Kondisi
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Lokasi & Kondisi',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 12),
                _buildInfoBaris(
                  icon: Icons.location_on_outlined,
                  label: 'Lokasi Rak / Gudang',
                  nilai: lokasi,
                ),
                const Divider(height: 20),
                _buildInfoBaris(
                  icon: Icons.verified_outlined,
                  label: 'Kondisi Fisik',
                  nilai: kondisi == 'baik'
                      ? 'Kondisi Baik & Siap Pakai'
                      : 'Perlu Servis (Rusak Ringan)',
                  warnaNilai: kondisi == 'baik'
                      ? const Color(0xFF047857)
                      : const Color(0xFFD97706),
                ),
              ],
            ),
          ),
        ],
      ),
      // Tombol CTA menempel di bawah layar; nonaktif otomatis jika stok tersedia = 0
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: bisaPinjam
                  ? () async {
                      final berhasil = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FormPeminjamanScreen(
                            barangAwal: item,
                            daftarSemuaBarang: daftarSemuaBarang,
                          ),
                        ),
                      );
                      if (berhasil == true && context.mounted) {
                        Navigator.pop(context, true);
                      }
                    }
                  : null,
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: Text(
                bisaPinjam ? 'Ajukan Pinjaman' : 'Stok Tidak Tersedia',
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
        ),
      ),
    );
  }

  /// Menampilkan kotak ikon kategori sebagai fallback jika barang tidak memiliki foto atau gagal dimuat.
  Widget _buildBannerIkon(String? kodeKategori, Color warna) {
    return Container(
      height: 130,
      width: double.infinity,
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(_ikonKategori(kodeKategori), size: 58, color: warna),
      ),
    );
  }

  /// Menampilkan 1 kotak ringkasan angka stok (Tersedia, Total Unit, Dipinjam, atau Perbaikan).
  Widget _buildStatKotak({
    required String label,
    required String nilai,
    required Color warna,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 4),
            Text(
              '$nilai unit',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: warna,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Menampilkan 1 baris informasi spesifikasi (ikon, label keterangan, dan nilainya).
  Widget _buildInfoBaris({
    required IconData icon,
    required String label,
    required String nilai,
    Color? warnaNilai,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF4F46E5)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                nilai,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: warnaNilai ?? const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
