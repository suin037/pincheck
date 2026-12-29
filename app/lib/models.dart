class Candidate {
  Candidate({
    required this.cid,
    required this.title,
    required this.reasons,
    required this.defaultSelected,
    this.address,
    this.todo,
    this.region,
    this.timeSec,
    this.evidence,
    this.isGuess = false,
    this.noPlace = false,
  });

  final int cid;
  final String title;
  final List<String> reasons;
  final bool defaultSelected;
  final String? address;
  final String? todo;
  final String? region;
  final int? timeSec;
  final String? evidence;
  final bool isGuess;
  final bool noPlace;

  factory Candidate.fromJson(Map<String, dynamic> j) {
    final place = j['place'] as Map<String, dynamic>?;
    return Candidate(
      cid: j['cid'] as int,
      title: (j['name'] ?? place?['display_name'] ?? '이름 확인 필요').toString(),
      reasons: [for (final r in (j['reasons'] as List? ?? [])) r.toString()],
      defaultSelected: j['default_selected'] == true,
      address: _shortAddress(place) ?? j['area'] as String?,
      todo: j['todo'] as String?,
      region: joinRegion(j['city'] as String?, j['town'] as String?),
      timeSec: (j['time_sec'] as num?)?.toInt(),
      evidence: j['evidence'] as String?,
      isGuess: j['place_is_guess'] == true,
      noPlace: place == null,
    );
  }
}

class TripMap {
  TripMap({required this.id, required this.name, this.city, this.departOn, this.returnOn, this.checkOn});

  final String id;
  final String name;
  final String? city;
  final DateTime? departOn;
  final DateTime? returnOn;
  // 사용자가 따로 정한 핀체크인 날. 없으면 출발 하루 전
  final DateTime? checkOn;

  factory TripMap.fromJson(Map<String, dynamic> j) {
    return TripMap(
      id: j['id'].toString(),
      name: (j['name'] ?? '여행 지도').toString(),
      city: j['city'] as String?,
      departOn: DateTime.tryParse(j['depart_on']?.toString() ?? ''),
      returnOn: DateTime.tryParse(j['return_on']?.toString() ?? ''),
      checkOn: DateTime.tryParse(j['check_on']?.toString() ?? ''),
    );
  }

  // 위쪽 바에 보이는 줄: 12/18 – 12/21 · 도쿄
  String get period {
    final d = departOn;
    final parts = <String>[
      if (d != null) returnOn == null ? '${monthDay(d)} 출발' : '${monthDay(d)} – ${monthDay(returnOn!)}',
      if (city != null && city!.isNotEmpty) city!,
    ];
    return parts.isEmpty ? '출발일을 정해 주세요.' : parts.join(' · ');
  }

  // 출발까지 남은 날. 출발일이 없으면 null
  int? daysLeft([DateTime? today]) {
    final d = departOn;
    if (d == null) return null;
    final t = today ?? DateTime.now();
    return DateTime(d.year, d.month, d.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  }

  DateTime? get checkInDate => checkOn ?? departOn?.subtract(const Duration(days: 1));

  // 핀체크인하는 날부터 출발 당일까지 핀체크인을 열어 둠
  bool isCheckInDay([DateTime? today]) {
    final ci = checkInDate;
    final d = departOn;
    if (ci == null || d == null) return false;
    final t = today ?? DateTime.now();
    final day = DateTime(t.year, t.month, t.day);
    return !day.isBefore(DateTime(ci.year, ci.month, ci.day)) && !day.isAfter(DateTime(d.year, d.month, d.day));
  }

  String get checkInLabel => checkInLabelFor(departOn, checkInDate);
}

// 서버 상태 4가지를 화면에서는 3색으로 보여 줌. 끝남과 바뀜은 둘 다 다시 봐야 해서 빨강으로 묶음
enum Verdict { unchecked, ok, issue, unknown }

Verdict verdictOf(String? status) {
  return switch (status) {
    // 직접 확인: 확인 필요로 나왔지만 사용자가 직접 확인하고 갈 수 있다고 바꾼 곳
    '유효' || '직접 확인' => Verdict.ok,
    '종료' || '변경' => Verdict.issue,
    '확인 불가' => Verdict.unknown,
    _ => Verdict.unchecked,
  };
}

String verdictLabel(Verdict v) {
  return switch (v) {
    Verdict.ok => '갈 수 있어요',
    Verdict.issue => '확인 필요',
    Verdict.unknown => '아직 몰라요',
    Verdict.unchecked => '핀체크인 전',
  };
}

class Pin {
  Pin({
    required this.id,
    required this.name,
    required this.reasons,
    this.address,
    this.lat,
    this.lng,
    this.checkStatus,
    this.checkNote,
    this.checkSource,
    this.checkedAt,
    this.savedBy,
    this.savedByIds = const [],
    this.todo,
    this.todoByUser = false,
    this.region,
    this.category,
    this.sourceUrl,
    this.timeSec,
    this.createdAt,
    this.mapsUrl,
    this.area,
  });

  final String id;
  final String name;
  final List<String> reasons;
  final String? address;
  final double? lat;
  final double? lng;
  final String? checkStatus;
  final String? checkNote;
  final String? checkSource;
  final DateTime? checkedAt;
  final String? savedBy;
  final List<String> savedByIds;
  final String? todo;
  // 여행자가 직접 고친 할 일이면 true
  final bool todoByUser;
  final String? region;
  final String? category;
  final String? sourceUrl;
  final int? timeSec;
  final DateTime? createdAt;
  final String? mapsUrl;
  final String? area;

  bool get hasPosition => lat != null && lng != null;
  Verdict get verdict => verdictOf(checkStatus);

  // 할 일이 없는 예전 핀은 이유 첫 문장으로 대신함
  String get headline => todo ?? (reasons.isNotEmpty ? reasons.first : '');
  // 도시·동네가 없는 예전 핀은 긴 주소 대신 영상에서 뽑은 지역 이름을 씀
  String? get place => region ?? area ?? address;

  factory Pin.fromJson(Map<String, dynamic> j) {
    final place = j['place'] as Map<String, dynamic>?;
    final detail = j['check_detail'] as Map<String, dynamic>?;
    final status = j['check_status'] as String?;
    return Pin(
      id: j['id'].toString(),
      name: (j['name'] ?? '이름 없음').toString(),
      reasons: [for (final r in (j['reasons'] as List? ?? [])) r.toString()],
      address: _shortAddress(place) ?? j['area'] as String?,
      lat: (place?['lat'] as num?)?.toDouble(),
      lng: (place?['lng'] as num?)?.toDouble(),
      checkStatus: status,
      checkNote: detail?['reason'] as String? ?? statusNote(status),
      checkSource: detail?['source'] as String? ?? place?['maps_url'] as String?,
      checkedAt: DateTime.tryParse(j['checked_at']?.toString() ?? '')?.toLocal(),
      savedBy: j['saved_by'] as String?,
      savedByIds: [for (final x in (j['saved_by_ids'] as List? ?? [])) x.toString()],
      todo: j['todo'] as String?,
      todoByUser: j['todo_by_user'] != null,
      region: joinRegion(j['city'] as String?, j['town'] as String?),
      category: j['category'] as String?,
      sourceUrl: j['source_url'] as String?,
      timeSec: (j['time_sec'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '')?.toLocal(),
      mapsUrl: place?['maps_url'] as String?,
      area: j['area'] as String?,
    );
  }
}

String formatTime(int sec) {
  final m = sec ~/ 60;
  final s = (sec % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

// "출발 하루 전", "출발 7일 전"
String checkInLabelFor(DateTime? depart, DateTime? checkIn) {
  if (depart == null || checkIn == null) return '';
  final n = DateTime(depart.year, depart.month, depart.day)
      .difference(DateTime(checkIn.year, checkIn.month, checkIn.day))
      .inDays;
  return n <= 1 ? '출발 하루 전' : '출발 $n일 전';
}

String monthDay(DateTime d) => '${d.month}/${d.day}';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String koreanDate(DateTime d) => '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// 담은 지 하루가 안 됐으면 "방금", "3시간 전", 아니면 날짜
String ago(DateTime? t, [DateTime? now]) {
  if (t == null) return '';
  final diff = (now ?? DateTime.now()).difference(t);
  if (diff.inMinutes < 10) return '방금';
  if (diff.inHours < 1) return '${diff.inMinutes}분 전';
  if (diff.inHours < 24) return '${diff.inHours}시간 전';
  return '${t.month}.${t.day}';
}

// 담은 날짜: "12월 7일"
String savedDay(DateTime? t) => t == null ? '' : '${t.month}월 ${t.day}일';

String? joinRegion(String? city, String? town) {
  final parts = [city, town].where((x) => x != null && x.trim().isNotEmpty).toList();
  return parts.isEmpty ? null : parts.join(' · ');
}

// 유튜브는 저장된 시간 2초 전부터 재생. 쇼츠 주소는 시작 시간을 무시해서 일반 주소로 바꿈
String? videoLink(String? url, int? timeSec) {
  if (url == null) return null;
  final m = RegExp(r'(?:youtu\.be/|shorts/|[?&]v=)([\w-]{11})').firstMatch(url);
  if (m == null) return url;
  final start = timeSec != null && timeSec > 2 ? timeSec - 2 : 0;
  return 'https://www.youtube.com/watch?v=${m.group(1)}${start > 0 ? '&t=${start}s' : ''}';
}

bool canJumpInVideo(String? url) => url != null && RegExp(r'youtu\.?be').hasMatch(url);

const _categories = {
  'food': '음식점',
  'cafe': '카페·디저트',
  'bar': '술집',
  'exhibition': '전시',
  'popup': '팝업',
  'shop': '쇼핑',
  'sight': '볼거리',
  'lodging': '숙소',
  'transport': '교통',
};

String? categoryLabel(String? code) => _categories[code];

String? _shortAddress(Map<String, dynamic>? place) {
  return place?['short_address'] as String? ?? place?['address'] as String?;
}

// 카드에는 짧은 결론만. 자세한 이유는 상세 화면에서
String? cardNote(String? status) {
  return switch (status) {
    '유효' => '지금 영업 중이에요.',
    '직접 확인' => '직접 확인한 곳이에요.',
    '종료' => '폐업해서 갈 수 없어요.',
    '변경' => '바뀐 점이 있어요. 눌러서 확인해 주세요.',
    '확인 불가' => '정보를 찾지 못했어요. 눌러서 확인해 주세요.',
    _ => null,
  };
}

String? statusNote(String? status) {
  return switch (status) {
    '유효' => '지금 영업 중이에요.',
    '직접 확인' => '직접 확인한 곳이에요.',
    '종료' => '폐업해서 갈 수 없어요.',
    '변경' => '임시 휴업 중이에요.',
    '확인 불가' => '정보를 찾지 못했어요. 직접 확인해 주세요.',
    _ => null,
  };
}
