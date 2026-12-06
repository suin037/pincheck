import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// 키를 index.html에 적으면 GitHub에 올라가서, 실행할 때 받은 키로 지도 스크립트를 넣음
Future<void> loadMapsScript(String key) {
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = 'https://maps.googleapis.com/maps/api/js?key=$key'
    ..async = true;
  script.addEventListener('load', ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS);
  script.addEventListener('error', ((web.Event _) {
    if (!done.isCompleted) done.completeError(Exception('지도 스크립트를 불러오지 못했어요.'));
  }).toJS);
  web.document.head!.appendChild(script);
  return done.future;
}
