class Candidate {
  Candidate({
    required this.cid,
    required this.title,
    required this.reasons,
    required this.defaultSelected,
    this.address,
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
      address: place?['address'] as String? ?? j['area'] as String?,
      timeSec: (j['time_sec'] as num?)?.toInt(),
      evidence: j['evidence'] as String?,
      isGuess: j['place_is_guess'] == true,
      noPlace: place == null,
    );
  }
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
  });

  final String id;
  final String name;
  final List<String> reasons;
  final String? address;
  final double? lat;
  final double? lng;
  final String? checkStatus;

  bool get hasPosition => lat != null && lng != null;

  factory Pin.fromJson(Map<String, dynamic> j) {
    final place = j['place'] as Map<String, dynamic>?;
    return Pin(
      id: j['id'].toString(),
      name: (j['name'] ?? '이름 없음').toString(),
      reasons: [for (final r in (j['reasons'] as List? ?? [])) r.toString()],
      address: place?['address'] as String? ?? j['area'] as String?,
      lat: (place?['lat'] as num?)?.toDouble(),
      lng: (place?['lng'] as num?)?.toDouble(),
      checkStatus: j['check_status'] as String?,
    );
  }
}

String formatTime(int sec) {
  final m = sec ~/ 60;
  final s = (sec % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
