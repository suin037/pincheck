import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'web_url.dart';

// 개인정보 처리방침, 이용약관 (웹 폴더의 privacy.html, terms.html)
const siteUrl = 'https://pincheck-travel.netlify.app';

Future<void> openPolicy(String page) => launchUrl(
      kIsWeb ? Uri.base.resolve(page) : Uri.parse('$siteUrl/$page'),
      mode: LaunchMode.externalApplication,
    );

// 카카오 키는 빌드할 때 --dart-define 으로 넣음
const kakaoNativeKey = String.fromEnvironment('KAKAO_NATIVE_KEY');
const kakaoRestKey = String.fromEnvironment('KAKAO_REST_KEY');
// 안드로이드 구글 로그인용: Firebase 콘솔 > Authentication > Google > 웹 클라이언트 ID
const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

// 로그인 (구글, 카카오, 이메일). 로그인 상태는 Firebase가 기기에 기억함
class Account {
  static final _auth = FirebaseAuth.instance;
  static bool _googleReady = false;

  static User? get user => _auth.currentUser;
  static String? get uid => user?.uid;
  static Stream<User?> get changes => _auth.authStateChanges();

  static void init() {
    if (!kIsWeb && kakaoNativeKey.isNotEmpty) kakao.KakaoSdk.init(nativeAppKey: kakaoNativeKey);
  }

  static Future<String?> idToken() async => user?.getIdToken();

  // 어떤 방법으로 로그인했는지 (서랍 메뉴에 표시)
  static String? get method {
    final u = user;
    if (u == null) return null;
    if (u.uid.startsWith('kakao:')) return '카카오';
    for (final p in u.providerData) {
      if (p.providerId == 'google.com') return 'Google';
    }
    return u.email;
  }

  static Future<void> google() async {
    if (kIsWeb) {
      await _auth.signInWithPopup(GoogleAuthProvider());
      return;
    }
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(
          serverClientId: googleServerClientId.isEmpty ? null : googleServerClientId);
      _googleReady = true;
    }
    final account = await GoogleSignIn.instance.authenticate();
    await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: account.authentication.idToken));
  }

  static String get _webRedirect => Uri.base.origin;

  // 앱: 카카오 SDK로 받은 토큰을 서버에서 Firebase 로그인으로 바꿈
  // 웹: 카카오 로그인 페이지로 넘어갔다가 돌아오면 finishKakaoRedirect에서 마무리
  static Future<void> kakaoLogin(Api api) async {
    if (kIsWeb) {
      final uri = Uri.https('kauth.kakao.com', '/oauth/authorize', {
        'client_id': kakaoRestKey,
        'redirect_uri': _webRedirect,
        'response_type': 'code',
        'state': 'kakao',
      });
      await launchUrl(uri, webOnlyWindowName: '_self');
      return;
    }
    kakao.OAuthToken token;
    if (await kakao.isKakaoTalkInstalled()) {
      try {
        token = await kakao.UserApi.instance.loginWithKakaoTalk();
      } catch (e) {
        // 카카오톡에서 직접 취소한 경우는 그대로 끝내고, 그 밖의 문제면 카카오계정 로그인으로
        if (e is PlatformException && e.code == 'CANCELED') rethrow;
        token = await kakao.UserApi.instance.loginWithKakaoAccount();
      }
    } else {
      token = await kakao.UserApi.instance.loginWithKakaoAccount();
    }
    await _auth.signInWithCustomToken(await api.kakaoToken(token.accessToken));
  }

  static Future<bool> finishKakaoRedirect(Api api) async {
    if (!kIsWeb) return false;
    final q = Uri.base.queryParameters;
    if (q['state'] != 'kakao' || q['code'] == null) return false;
    clearQuery();
    await _auth.signInWithCustomToken(await api.kakaoCode(q['code']!, _webRedirect));
    return true;
  }

  static Future<void> emailSignIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  static Future<void> emailSignUp(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  static Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email);

  static Future<void> signOut() async {
    await _auth.signOut();
    if (kIsWeb) return;
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {}
    try {
      await kakao.UserApi.instance.logout();
    } catch (_) {}
  }

  // 사용자에게 보여 줄 오류 문장. 직접 취소한 경우는 null
  static String? message(Object e) {
    if (e is GoogleSignInException && e.code == GoogleSignInExceptionCode.canceled) return null;
    if (e is PlatformException && e.code == 'CANCELED') return null;
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'popup-closed-by-user' || 'cancelled-popup-request' || 'web-context-canceled' => null,
        'invalid-email' => '이메일 주소를 다시 확인해 주세요.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => '이메일 또는 비밀번호가 맞지 않아요.',
        'email-already-in-use' => '이미 가입된 이메일이에요. 로그인해 주세요.',
        'weak-password' => '비밀번호는 6자 이상으로 정해 주세요.',
        'too-many-requests' => '시도가 많았어요. 잠시 뒤 다시 해 주세요.',
        'network-request-failed' => '인터넷 연결을 확인해 주세요.',
        'account-exists-with-different-credential' => '같은 이메일이 다른 방법으로 가입돼 있어요. 그 방법으로 로그인해 주세요.',
        _ => '로그인하지 못했어요. (${e.code})',
      };
    }
    if (e is ApiError) return e.message;
    return '로그인하지 못했어요. 잠시 뒤 다시 해 주세요.';
  }
}
