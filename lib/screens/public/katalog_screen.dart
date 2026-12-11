import 'package:flutter/material.dart';
import '../admin/login_admin_screen.dart';

class KatalogScreen extends StatelessWidget {
  const KatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("INVENIO - Katalog Alat"),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          // Tombol penghubung ke bagian Admin milikmu
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginAdminScreen()),
              );
            },
            icon: const Icon(Icons.admin_panel_settings, color: Colors.white),
            label: const Text("Portal Staf", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: const Center(
        child: Text("Halaman Katalog Publik (Bagian Zaki)"),
      ),
    );
  }
}