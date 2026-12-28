import 'package:shared_preferences/shared_preferences.dart';

// 이 기기에서 만들었거나 초대받은 여행 지도 목록과 지금 보는 지도
class Trips {
  static const _current = 'map_id';
  static const _all = 'map_ids';

  static Future<String?> current() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_current);
  }

  static Future<List<String>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_all) ?? [];
    final cur = prefs.getString(_current);
    // 목록을 만들기 전 버전에서 쓰던 지도도 목록에 넣음
    if (cur != null && !ids.contains(cur)) ids.insert(0, cur);
    return ids;
  }

  static Future<void> open(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await all();
    ids.remove(id);
    ids.insert(0, id);
    await prefs.setStringList(_all, ids);
    await prefs.setString(_current, id);
  }

  // 다른 기기에서 담은 지도를 목록 뒤에 붙임 (지금 보는 지도는 그대로)
  static Future<void> merge(Iterable<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await Trips.all();
    for (final id in ids) {
      if (!all.contains(id)) all.add(id);
    }
    await prefs.setStringList(_all, all);
    if (prefs.getString(_current) == null && all.isNotEmpty) await prefs.setString(_current, all.first);
  }

  static Future<void> forget(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await all()
      ..remove(id);
    await prefs.setStringList(_all, ids);
    if (prefs.getString(_current) == id) {
      if (ids.isEmpty) {
        await prefs.remove(_current);
      } else {
        await prefs.setString(_current, ids.first);
      }
    }
  }

  // 출발 하루 전 팝업을 하루에 한 번만 띄우려고 날짜를 기억함
  static Future<bool> popupShown(String id, String day) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('checkin_popup_$id') == day;
  }

  static Future<void> markPopup(String id, String day) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('checkin_popup_$id', day);
  }
}
