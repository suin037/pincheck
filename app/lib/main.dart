import 'dart:ui';

import 'package:flutter/material.dart';

import 'home_page.dart';
import 'map_config.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await prepareMaps();
  runApp(const PinCheckApp());
}

class PinCheckApp extends StatelessWidget {
  const PinCheckApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PinCheck',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // 웹에서도 마우스로 목록과 시트를 끌 수 있게
      scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      home: const HomePage(),
    );
  }
}
