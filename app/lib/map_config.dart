import 'package:flutter/foundation.dart';

import 'maps_loader.dart';

// 웹 지도 키: flutter run -d chrome --web-port 5000 --dart-define=MAPS_KEY=...
const mapsKey = String.fromEnvironment('MAPS_KEY');

bool mapsReady = !kIsWeb;

Future<void> prepareMaps() async {
  if (!kIsWeb || mapsKey.isEmpty) return;
  try {
    await loadMapsScript(mapsKey);
    mapsReady = true;
  } catch (_) {
    mapsReady = false;
  }
}
