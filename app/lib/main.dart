import 'package:flutter/material.dart';

import 'home_page.dart';

void main() {
  runApp(const PinCheckApp());
}

class PinCheckApp extends StatelessWidget {
  const PinCheckApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PinCheck',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F3A68)),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}
