import 'dart:convert';

import 'package:http/http.dart' as http;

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

  Future<List<dynamic>> runCheck(String mapId) async {
    return List<dynamic>.from(await _post('/maps/$mapId/check'));
  }
}
