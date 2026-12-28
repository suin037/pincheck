import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'account.dart';
import 'firebase_options.dart';
import 'home_page.dart';
import 'map_config.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  Account.init();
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
