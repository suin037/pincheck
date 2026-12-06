import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// 가설 검정용 행동 기록. 중간발표 때와 같은 구글시트(Apps Script) app_events 탭에 한 줄씩 쌓음
// 주소는 빌드할 때 --dart-define=LOG_URL=https://script.google.com/macros/s/.../exec 로 넣음
const _logUrl = String.fromEnvironment('LOG_URL');

class Track {
  static String? _member;
  static String? _utm;
  static final String _session = List.generate(6, (_) => Random().nextInt(36).toRadixString(36)).join();
  static final Set<String> _once = {};

  static Future<void> start(String memberId) async {
    _member = memberId;
    _once.clear();
    final prefs = await SharedPreferences.getInstance();
    // 처음 들어온 홍보 채널(?utm=)을 기억해서 이후 기록에도 붙임
    final fromLink = kIsWeb ? Uri.base.queryParameters['utm'] : null;
    if (fromLink != null && prefs.getString('utm') == null) await prefs.setString('utm', fromLink);
    _utm = prefs.getString('utm');
  }

  // 시트 첫 줄 열 이름과 같아야 저장됨: id, time_stamp, session, event, screen, value, map_id, utm, device
  static void log(String event, {String screen = '', String? mapId, Object? value}) {
    final member = _member;
    if (_logUrl.isEmpty || member == null) return;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final row = {
      'id': member,
      'time_stamp': '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
      'session': _session,
      'event': event,
      'screen': screen,
      'value': value?.toString() ?? '',
      'map_id': mapId ?? '',
      'utm': _utm ?? '',
      'device': kIsWeb ? 'web' : defaultTargetPlatform.name,
    };
    final uri = Uri.parse(_logUrl).replace(queryParameters: {
      'action': 'insert',
      'table': 'app_events',
      'data': jsonEncode(row),
    });
    // 실패해도 앱 사용에는 영향이 없게 조용히 넘어감
    http.get(uri).then((_) {}, onError: (_) {});
  }

  // 스크롤처럼 계속 생기는 행동은 한 번만 기록
  static void once(String key, String event, {String screen = '', String? mapId, Object? value}) {
    if (_once.add(key)) log(event, screen: screen, mapId: mapId, value: value);
  }
}

// 계속 쓰고 싶다는 사람의 이메일. 가설과는 별개로 "앞으로 쓰겠다"는 신호를 모음
// 시트 app_signup 탭 첫 줄: id, time_stamp, email, utm, device, from
Future<bool> sendSignup(String email, String from) async {
  final member = Track._member;
  if (_logUrl.isEmpty || member == null) return false;
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final row = {
    'id': member,
    'time_stamp': '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
    'email': email,
    'utm': Track._utm ?? '',
    'device': kIsWeb ? 'web' : defaultTargetPlatform.name,
    'from': from,
  };
  final uri = Uri.parse(_logUrl).replace(queryParameters: {
    'action': 'insert',
    'table': 'app_signup',
    'data': jsonEncode(row),
  });
  try {
    await http.get(uri);
    return true;
  } catch (_) {
    // 웹에서는 응답을 못 읽어도 시트에는 들어가는 경우가 많아서 성공으로 봄
    return kIsWeb;
  }
}
