import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/api_config.dart';
import 'dashboard_admin_screen.dart';

/// Halaman Login Portal Staf & Admin (UC-03) yang dilengkapi perekaman lokasi GPS otomatis.
/// Mendukung dua peran staf dari Backend Laravel: `admin` (persetujuan) dan `petugas` (serah terima/kembali).
class LoginAdminScreen extends StatefulWidget {
  const LoginAdminScreen({super.key});

  @override
  State<LoginAdminScreen> createState() => _LoginAdminScreenState();
}

/// State pengelola form login, pengambilan koordinat GPS, panggilan API login, dan penyimpanan sesi lokal.
class _LoginAdminScreenState extends State<LoginAdminScreen> {
  final _formKey = GlobalKey<FormState>(); // Kunci validasi form login
  final _emailController = TextEditingController(); // Input email staf/admin
  final _passwordController = TextEditingController(); // Input password staf/admin

  bool _rememberMe = false; // Simpan email jika dicentang
  bool _obscurePassword = true; // Sembunyikan/tampilkan teks password
  bool _isLoading = false; // Status loading proses GPS & login
  String _statusGps = "Koordinat GPS akan direkam otomatis saat login."; // Info status GPS di UI

  /// Dipanggil saat halaman dibuka untuk mengisi otomatis email jika "Ingat Saya" pernah aktif.
  @override
  void initState() {
    super.initState();
    _loadSavedEmail();
  }

  /// [BACA DATA] Memuat email yang tersimpan di penyimpanan lokal (`SharedPreferences`) jika opsi "Ingat Saya" aktif.
  Future<void> _loadSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('saved_email');
    if (savedEmail != null && savedEmail.isNotEmpty) {
      setState(() {
        _emailController.text = savedEmail;
        _rememberMe = true;
      });
    }
  }

  /// Memeriksa layanan & izin lokasi HP lalu mengambil koordinat GPS terbaru dengan akurasi tinggi.
  Future<Position> _determinePosition() async {
    // Mengecek apakah fitur GPS / Location Service di HP sedang aktif
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Layanan GPS tidak aktif. Harap aktifkan lokasi/GPS perangkat Anda.');
    }

    // Mengecek dan meminta izin akses lokasi jika belum diberikan oleh pengguna
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Izin lokasi ditolak. Login admin wajib menyertakan koordinat GPS.');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Izin lokasi ditolak permanen. Aktifkan izin lokasi di pengaturan aplikasi.');
    }

    // Mengambil titik koordinat GPS saat ini (batas waktu tunggu maksimal 15 detik)
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  }

  /// Menyimpan Bearer Token Sanctum, profil staf, preferensi "Ingat Saya", serta log riwayat koordinat login ke `SharedPreferences`.
  Future<void> _saveLoginSessionAndLocation({
    required String token,
    required Map<String, dynamic> userData,
    required Position position,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // 1. Simpan Bearer Token & Profil Admin
    await prefs.setString('auth_token', token);
    await prefs.setString('user_name', userData['name'] ?? userData['nama'] ?? 'Staf Admin');
    await prefs.setString('user_email', userData['email'] ?? _emailController.text.trim());
    await prefs.setString('user_role', userData['role'] ?? 'admin');

    // 2. Simpan preferensi "Ingat Saya"
    if (_rememberMe) {
      await prefs.setString('saved_email', _emailController.text.trim());
    } else {
      await prefs.remove('saved_email');
    }

    // 3. Simpan riwayat log lokasi login ke penyimpanan internal (JSON List)
    final List<String> historyList = prefs.getStringList('login_location_history') ?? [];
    final newLog = {
      'email': userData['email'] ?? _emailController.text.trim(),
      'nama': userData['name'] ?? userData['nama'] ?? 'Staf Admin',
      'role': userData['role'] ?? 'admin',
      'latitude': position.latitude,
      'longitude': position.longitude,
      'login_at': DateTime.now().toIso8601String(),
    };
    historyList.insert(0, jsonEncode(newLog)); // Tambahkan di urutan paling atas
    await prefs.setStringList('login_location_history', historyList);
  }

  /// Menjalankan alur login staf: validasi form -> ambil GPS -> kirim `POST /auth/login/staff` -> simpan sesi -> masuk dashboard.
  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _statusGps = "Mengambil koordinat GPS perangkat...";
    });

    try {
      // Langkah 1: Ambil koordinat GPS wajib sebelum autentikasi
      final Position position = await _determinePosition();

      setState(() {
        _statusGps =
            "Lokasi terdeteksi: ${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}. Memverifikasi akun...";
      });

      // Langkah 2: Hit API POST /auth/login/staff
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login/staff'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'email': _emailController.text.trim(),
          'password': _passwordController.text,
          'remember': _rememberMe,
        }),
      );

      final Map<String, dynamic> body = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        // Ekstrak token & user dari berbagai kemungkinan struktur respons Laravel Sanctum
        final data = body['data'] ?? body;
        final String? token = data['token'] ?? data['access_token'] ?? body['token'];
        final Map<String, dynamic> userData =
            (data['user'] is Map<String, dynamic>) ? data['user'] : {};

        if (token == null || token.isEmpty) {
          throw Exception('Token autentikasi tidak ditemukan pada respons server.');
        }

        // Langkah 3: Simpan token & log lokasi GPS ke shared_preferences
        await _saveLoginSessionAndLocation(
          token: token,
          userData: userData,
          position: position,
        );

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Login berhasil! Lokasi (${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}) tersimpan.',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );

        // Pindah ke Dashboard Admin (UC-04)
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const DashboardAdminScreen()),
        );
      } else if (response.statusCode == 401 || response.statusCode == 422) {
        throw Exception(body['message'] ?? 'Email atau password staf tidak valid.');
      } else if (response.statusCode == 429) {
        throw Exception('Terlalu banyak percobaan login. Silakan tunggu 1 menit.');
      } else {
        throw Exception(body['message'] ?? 'Gagal login (Kode: ${response.statusCode}).');
      }
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _statusGps = "Gagal: $errorMsg";
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// Membersihkan controller email dan password dari memori saat halaman login ditutup.
  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Membangun tampilan form login Portal Staf lengkap dengan kartu status GPS dan indikator loading.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text("Portal Staf & Admin"),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 56,
                        color: Colors.indigo,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        "Login Admin Kantor",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Otorisasi Sirkulasi Inventaris Broadcast",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Input Email
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: "Email Staf",
                          hintText: "admin@invenio.tv",
                          prefixIcon: const Icon(Icons.email_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return "Email wajib diisi";
                          }
                          if (!value.contains('@')) {
                            return "Format email tidak valid";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Input Password
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: "Password",
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return "Password wajib diisi";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),

                      // Checkbox Ingat Saya
                      Row(
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            activeColor: Colors.indigo,
                            onChanged: (val) {
                              setState(() {
                                _rememberMe = val ?? false;
                              });
                            },
                          ),
                          const Text("Ingat Saya"),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Indikator Status GPS
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.indigo.shade100),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.my_location,
                              size: 18,
                              color: Colors.indigo,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _statusGps,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.indigo.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Tombol Masuk
                      SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : _handleLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.indigo,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.login),
                          label: Text(
                            _isLoading ? "Memproses..." : "Masuk & Rekam Lokasi",
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}