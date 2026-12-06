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
      home: const HomePage(),
    );
  }
}
