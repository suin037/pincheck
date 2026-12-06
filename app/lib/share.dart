import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('pincheck/share');
final _url = RegExp(r'https?://\S+');

// 공유한 글에는 영상 제목이 같이 붙어 올 때가 있어서 첫 링크만 꺼냄
String? firstUrl(String? text) => text == null ? null : _url.firstMatch(text)?.group(0);

// 안드로이드 공유 메뉴로 받은 링크를 넘겨줌. 웹은 주소의 ?url= 로 받음 (아이폰 단축어용)
Future<void> listenShared(void Function(String url) onUrl) async {
  if (kIsWeb) {
    final u = firstUrl(Uri.base.queryParameters['url']);
    if (u != null) onUrl(u);
    return;
  }
  if (defaultTargetPlatform != TargetPlatform.android) return;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'shared') {
      final u = firstUrl(call.arguments as String?);
      if (u != null) onUrl(u);
    }
  });
  final first = firstUrl(await _channel.invokeMethod<String>('takeShared'));
  if (first != null) onUrl(first);
}
