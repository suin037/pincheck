import 'package:web/web.dart' as web;

// 카카오 로그인에서 돌아온 ?code=... 를 주소창에서 지움 (새로고침해도 다시 처리하지 않게)
void clearQuery() {
  web.window.history.replaceState(null, '', web.window.location.pathname);
}

// 카카오톡, 인스타 같은 앱 안 브라우저에서 열었는지 (홈 화면 추가가 안 돼서 사파리로 먼저 열어야 함)
String? inAppBrowser() {
  final ua = web.window.navigator.userAgent;
  if (ua.contains('KAKAOTALK')) return '카카오톡';
  if (ua.contains('Instagram')) return '인스타그램';
  if (ua.contains('FBAN') || ua.contains('FBAV')) return '페이스북';
  if (ua.contains('NAVER(inapp')) return '네이버';
  if (ua.contains(' Line/')) return '라인';
  return null;
}
