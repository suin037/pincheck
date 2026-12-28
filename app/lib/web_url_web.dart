import 'package:web/web.dart' as web;

// 카카오 로그인에서 돌아온 ?code=... 를 주소창에서 지움 (새로고침해도 다시 처리하지 않게)
void clearQuery() {
  web.window.history.replaceState(null, '', web.window.location.pathname);
}
