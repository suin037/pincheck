import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

// 서버 주소는 실행할 때 --dart-define=API_URL=... 로 바꿀 수 있음
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://127.0.0.1:8000');

class ApiError implements Exception {
  ApiError(this.message, [this.status]);
  final String message;
  final int? status;

  @override
  String toString() => message;
}

class Api {
  Api([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('$apiUrl$path');

  // ngrok 무료 주소는 브라우저 요청 앞에 경고 페이지를 띄워서, 이 헤더로 건너뜀
  static const _headers = {'ngrok-skip-browser-warning': '1'};

  Future<dynamic> _get(String path) async {
    return _decode(await _client.get(_uri(path), headers: _headers));
  }

  Future<dynamic> _post(String path, [Map<String, dynamic>? body]) async {
    final res = await _client.post(
      _uri(path),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body ?? {}),
    );
    return _decode(res);
  }

  Future<dynamic> _put(String path, Map<String, dynamic> body) async {
    final res = await _client.put(
      _uri(path),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  dynamic _decode(http.Response res) {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      data = null;
    }
    if (res.statusCode >= 400) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiError(detail?.toString() ?? '서버 오류 (${res.statusCode})', res.statusCode);
    }
    return data;
  }

  Future<dynamic> _patch(String path, Map<String, dynamic> body) async {
    final res = await _client.patch(
      _uri(path),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> createMap({
    String? name,
    String? city,
    String? departOn,
    String? returnOn,
    String? checkOn,
  }) async {
    final body = {
      if (name != null) 'name': name,
      'city': city,
      'depart_on': departOn,
      'return_on': returnOn,
      'check_on': checkOn,
    };
    return Map<String, dynamic>.from(await _post('/maps', body));
  }

  Future<Map<String, dynamic>> editMap(String mapId, Map<String, dynamic> fields) async {
    return Map<String, dynamic>.from(await _patch('/maps/$mapId', fields));
  }

  Future<Map<String, dynamic>?> getMap(String mapId) async {
    try {
      return Map<String, dynamic>.from(await _get('/maps/$mapId'));
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> analyze(String mapId, String url, bool useVideo) async {
    final data = await _post('/maps/$mapId/analyze', {'url': url, 'use_video': useVideo});
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> getJob(String jobId) async {
    return Map<String, dynamic>.from(await _get('/jobs/$jobId'));
  }

  Future<List<dynamic>> savePins(String mapId, String jobId, List<int> cids, {String? by, String? byId}) async {
    final body = {'job_id': jobId, 'cids': cids, 'by': by, 'by_id': byId};
    return List<dynamic>.from(await _post('/maps/$mapId/pins', body));
  }

  Future<void> setMember(String mapId, String memberId, String name) async {
    await _put('/maps/$mapId/members/$memberId', {'name': name});
  }

  Future<List<dynamic>> listPins(String mapId) async {
    return List<dynamic>.from(await _get('/maps/$mapId/pins'));
  }

  Future<void> deletePin(String mapId, String pinId) async {
    _decode(await _client.delete(_uri('/maps/$mapId/pins/$pinId'), headers: _headers));
  }

  // 가고 싶은 이유(할 일)를 고침. 이미 핀체크인한 곳은 서버가 바로 다시 확인해서 돌려줌
  Future<Pin> updateTodo(String mapId, String pinId, String todo) async {
    final res = await _client.patch(_uri('/maps/$mapId/pins/$pinId'),
        headers: {..._headers, 'Content-Type': 'application/json'}, body: jsonEncode({'todo': todo}));
    return Pin.fromJson(Map<String, dynamic>.from(_decode(res)));
  }

  // 확인 필요로 나온 곳을 직접 확인하고 갈 수 있다고 바꿈
  Future<void> confirmPin(String mapId, String pinId) async {
    await _post('/maps/$mapId/pins/$pinId/confirm');
  }

  Future<List<dynamic>> runCheck(String mapId) async {
    return List<dynamic>.from(await _post('/maps/$mapId/check'));
  }

  // 로그인한 계정의 지도 목록 (Firebase 로그인 토큰을 같이 보냄)
  Map<String, String> _auth(String token) => {..._headers, 'Content-Type': 'application/json', 'Authorization': 'Bearer $token'};

  Future<String> kakaoToken(String accessToken) async {
    final data = await _post('/auth/kakao', {'access_token': accessToken});
    return data['token'] as String;
  }

  Future<String> kakaoCode(String code, String redirectUri) async {
    final data = await _post('/auth/kakao/code', {'code': code, 'redirect_uri': redirectUri});
    return data['token'] as String;
  }

  Future<List<dynamic>> addMyMaps(String token, List<String> mapIds) async {
    final res = await _client.post(_uri('/me/maps'), headers: _auth(token), body: jsonEncode({'map_ids': mapIds}));
    return List<dynamic>.from(_decode(res));
  }

  Future<void> removeMyMap(String token, String mapId) async {
    _decode(await _client.delete(_uri('/me/maps/$mapId'), headers: _auth(token)));
  }

  Future<void> deleteMe(String token) async {
    _decode(await _client.delete(_uri('/me'), headers: _auth(token)));
  }
}
