import 'package:flutter/material.dart';
import 'screens/public/katalog_screen.dart';

/// Titik masuk (entry point) utama aplikasi Flutter.
/// Fungsi ini dijalankan pertama kali saat aplikasi dibuka untuk merender widget akar [InvenioMobileApp].
void main() {
  runApp(const InvenioMobileApp());
}

/// Widget akar (root) aplikasi INVENIO Mobile yang mengatur tema global dan halaman awal.
class InvenioMobileApp extends StatelessWidget {
  const InvenioMobileApp({super.key});

  /// Membangun konfigurasi [MaterialApp]: judul, penghilang banner DEBUG, tema Material 3, dan halaman pertama.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Nama aplikasi yang tampil di task switcher / recent apps HP
      title: 'INVENIO Mobile',
      // Menyembunyikan pita label "DEBUG" di pojok kanan atas layar saat mode pengembangan
      debugShowCheckedModeBanner: false,
      // Konfigurasi tema warna utama berbasis Indigo dengan standar desain Material 3
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      // Halaman pertama yang langsung muncul saat aplikasi dibuka (Katalog Publik, tanpa wajib login)
      home: const KatalogScreen(),
    );
  }
}