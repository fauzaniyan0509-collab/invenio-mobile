import 'package:flutter/material.dart';
import 'screens/public/katalog_screen.dart';

void main() {
  runApp(const InvenioMobileApp());
}

class InvenioMobileApp extends StatelessWidget {
  const InvenioMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'INVENIO Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const KatalogScreen(),
    );
  }
}