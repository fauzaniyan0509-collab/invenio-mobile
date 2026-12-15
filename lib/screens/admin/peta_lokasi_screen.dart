import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_maps/maps.dart';

/// Halaman Peta Riwayat Lokasi Login Admin/Petugas.
/// Membaca daftar koordinat GPS yang direkam di `SharedPreferences` saat login dan menampilkannya pada OpenStreetMap (`SfMaps`).
class PetaLokasiScreen extends StatefulWidget {
  const PetaLokasiScreen({super.key});

  @override
  State<PetaLokasiScreen> createState() => _PetaLokasiScreenState();
}

/// State pengelola daftar riwayat koordinat, titik yang sedang dipilih, dan controller marker peta.
class _PetaLokasiScreenState extends State<PetaLokasiScreen> {
  List<Map<String, dynamic>> _history = []; // Daftar log lokasi login dari HP
  int _selectedIndex = 0; // Indeks riwayat yang disorot pin peta
  bool _isLoading = true; // Status loading baca SharedPreferences
  late MapTileLayerController _mapController; // Controller update pin marker peta

  /// Menginisialisasi controller peta dan langsung memuat riwayat koordinat login dari perangkat.
  @override
  void initState() {
    super.initState();
    _mapController = MapTileLayerController();
    _loadLocationHistory();
  }

  /// [BACA DATA] Membaca list JSON string `login_location_history` dari `SharedPreferences` lalu mengubahnya menjadi List Map.
  Future<void> _loadLocationHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList('login_location_history') ?? [];

    final parsed = rawList
        .map((item) => jsonDecode(item) as Map<String, dynamic>)
        .toList();

    setState(() {
      _history = parsed;
      _isLoading = false;
    });
  }

  /// Mengubah string waktu ISO-8601 menjadi format jam lokal Indonesia (`DD/MM/YYYY HH:mm WIB`).
  String _formatWaktu(String isoString) {
    try {
      final dt = DateTime.parse(isoString).toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      return "${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)} WIB";
    } catch (_) {
      return isoString;
    }
  }

  /// Memindahkan fokus pilihan daftar ke indeks tertentu dan memperbarui posisi marker pada peta.
  void _focusToPoint(int index) {
    setState(() {
      _selectedIndex = index;
    });
    _mapController.updateMarkers([0]);
  }

  /// Membangun tampilan atas berupa peta OpenStreetMap interaktif dan tampilan bawah berupa daftar log waktu & koordinat login.
  @override
  Widget build(BuildContext context) {
    final activePoint = _history.isNotEmpty ? _history[_selectedIndex] : null; // Titik lokasi aktif
    final double lat = activePoint != null
        ? (activePoint['latitude'] as num).toDouble()
        : -7.5561; // Latitude titik (default Solo)
    final double lng = activePoint != null
        ? (activePoint['longitude'] as num).toDouble()
        : 110.8317; // Longitude titik (default Solo)

    return Scaffold(
      appBar: AppBar(
        title: const Text("Riwayat Lokasi Login Admin"),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? const Center(
                  child: Text("Belum ada riwayat koordinat login tersimpan."),
                )
              : Column(
                  children: [
                    // Bagian Atas: Peta OpenStreetMap (SfMaps)
                    SizedBox(
                      height: 300,
                      width: double.infinity,
                      child: SfMaps(
                        layers: [
                          MapTileLayer(
                            controller: _mapController,
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            initialFocalLatLng: MapLatLng(lat, lng),
                            initialZoomLevel: 15,
                            zoomPanBehavior: MapZoomPanBehavior(
                              enablePinching: true,
                              enablePanning: true,
                              enableDoubleTapZooming: true,
                              enableMouseWheelZooming: true,
                            ),
                            initialMarkersCount: 1,
                            markerBuilder: (BuildContext context, int index) {
                              final current = _history[_selectedIndex];
                              return MapMarker(
                                latitude: (current['latitude'] as num).toDouble(),
                                longitude:
                                    (current['longitude'] as num).toDouble(),
                                child: const Icon(
                                  Icons.location_on,
                                  color: Colors.red,
                                  size: 40,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    // Banner Info Koordinat Aktif
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      color: Colors.indigo.shade50,
                      child: Row(
                        children: [
                          const Icon(Icons.gps_fixed,
                              size: 18, color: Colors.indigo),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Titik Aktif: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)} (${activePoint!['email']})",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.indigo.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Bagian Bawah: Daftar Riwayat dari shared_preferences
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _history.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _history[index]; // Data 1 riwayat log login
                          final isSelected = index == _selectedIndex; // Penanda item sedang disorot di peta
                          return Card(
                            elevation: isSelected ? 3 : 1,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.indigo
                                    : Colors.grey.shade300,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: ListTile(
                              onTap: () => _focusToPoint(index),
                              leading: CircleAvatar(
                                backgroundColor: isSelected
                                    ? Colors.indigo
                                    : Colors.indigo.shade100,
                                child: Icon(
                                  Icons.person_pin_circle,
                                  color:
                                      isSelected ? Colors.white : Colors.indigo,
                                ),
                              ),
                              title: Text(
                                "${item['nama']} (${item['role']})",
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Text(
                                "${item['email']}\nLat: ${(item['latitude'] as num).toStringAsFixed(5)}, Lng: ${(item['longitude'] as num).toStringAsFixed(5)}\nWaktu: ${_formatWaktu(item['login_at'])}",
                                style: const TextStyle(fontSize: 12),
                              ),
                              isThreeLine: true,
                              trailing: isSelected
                                  ? const Chip(
                                      label: Text("Dipilih",
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.white)),
                                      backgroundColor: Colors.indigo,
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}