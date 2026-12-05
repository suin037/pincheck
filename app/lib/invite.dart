import 'package:flutter/foundation.dart';

// 앱(APK)에서 만든 초대 링크도 웹으로 열리게, 배포한 웹 주소를 빌드할 때 넣음
const webUrl = String.fromEnvironment('WEB_URL');

final _code = RegExp(r'[0-9a-f]{8}');

// 초대 링크(...?map=xxxx)나 지도 코드 8자리에서 지도 id를 꺼냄
String? parseMapCode(String text) {
  final t = text.trim().toLowerCase();
  final fromLink = Uri.tryParse(t)?.queryParameters['map'];
  if (fromLink != null && _code.hasMatch(fromLink)) return _code.firstMatch(fromLink)!.group(0);
  return RegExp(r'^[0-9a-f]{8}$').hasMatch(t) ? t : null;
}

String inviteLink(String mapId) {
  if (webUrl.isNotEmpty) {
    return Uri.parse(webUrl).replace(queryParameters: {'map': mapId}).toString();
  }
  if (kIsWeb) {
    final b = Uri.base;
    return Uri(scheme: b.scheme, host: b.host, port: b.port, path: b.path, queryParameters: {'map': mapId})
        .toString();
  }
  return mapId;
}

// 웹에서 초대 링크로 들어왔을 때 주소에 붙은 지도 id
String? invitedMapId() => kIsWeb ? parseMapCode(Uri.base.toString()) : null;
