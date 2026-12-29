import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'api.dart';
import 'checkin_page.dart';
import 'coach.dart';
import 'create_page.dart';
import 'detail_page.dart';
import 'find_page.dart';
import 'invite.dart';
import 'keep_using.dart';
import 'login_sheet.dart';
import 'models.dart';
import 'onboarding.dart';
import 'passport_drawer.dart';
import 'pin_map.dart';
import 'samples.dart';
import 'share.dart';
import 'stamp.dart';
import 'theme.dart';
import 'track.dart';
import 'trips.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _api = Api();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _map = GlobalKey<PinMapState>();
  final _sheetCtl = DraggableScrollableController();

  String? _nickname;
  String? _memberId;
  bool _onboarded = true;
  bool _loading = true;
  String? _error;
  String? _pendingUrl;

  TripMap? _trip;
  List<TripMap> _trips = [];
  List<Pin> _pins = [];
  Verdict? _filter;
  Pin? _bubble;
  double _sheet = _sheetStart;

  static const _sheetStart = 0.34;
  // 아직 담은 곳이 없으면 예시 버튼이 바로 보이게 패널을 더 올려 둠
  double get _sheetNow => _pins.isEmpty ? 0.52 : _sheetStart;
  // 예시 링크를 복사한 뒤 + 버튼을 누르기 전까지 말풍선으로 안내
  String? _guideUrl;
  final _fabKey = GlobalKey();
  // 예시를 처음 담은 뒤 둘러보기: 목록 → 카드 → 지도 핀 → 친구 초대 → 핀체크인 미리 해 보기 → 계속 쓰기 안내
  String? _tour;
  bool _sawCard = false;
  bool _sawPin = false;
  final _handleKey = GlobalKey();
  final _firstCardKey = GlobalKey();
  final _mapAnchorKey = GlobalKey();
  final _mapAreaKey = GlobalKey();
  final _inviteKey = GlobalKey();
  final _tryCheckKey = GlobalKey();

  void _tourTo(String? step) {
    if (step == _tour) return;
    setState(() => _tour = step);
    if (step != null) Track.log('tour', screen: 'home', mapId: _trip?.id, value: step);
  }

  StreamSubscription? _authSub;
  String? _lastUid;
  bool _started = false;
  bool _syncLater = false;

  @override
  void initState() {
    super.initState();
    _start();
    // 로그인하면 이 기기의 지도를 계정에 합치고, 계정에 있던 지도를 받아 옴
    _authSub = Account.changes.listen((user) {
      if (user?.uid == _lastUid) return;
      _lastUid = user?.uid;
      // 앱을 막 열었을 때는 첫 화면 준비가 끝난 뒤에 합침
      if (user != null) {
        if (_started) {
          _afterLogin();
        } else {
          _syncLater = true;
        }
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  // 지도에 담은 사람: 로그인했으면 계정, 아니면 이 기기
  String? get _byId => Account.uid ?? _memberId;

  bool _mine(Pin p) => p.savedByIds.contains(_memberId) || (Account.uid != null && p.savedByIds.contains(Account.uid));

  Future<void> _afterLogin() async {
    final user = Account.user;
    if (user == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      // 계정 이름이 있으면 그 이름을 쓰고, 이메일 가입처럼 없으면 지금 쓰는 이름을 계정에 넣음
      final account = user.displayName?.trim();
      if (account != null && account.isNotEmpty) {
        _nickname = account;
        await prefs.setString('nickname', account);
      } else if (_nickname != null) {
        await user.updateDisplayName(_nickname);
      }
      final token = await Account.idToken();
      if (token == null) return;
      final mine = await _api.addMyMaps(token, await Trips.all());
      final ids = [for (final m in mine) m['id'] as String];
      await Trips.merge(ids);
      if (_nickname != null) {
        for (final id in ids) {
          await _api.setMember(id, user.uid, _nickname!);
        }
      }
      final hadTrip = _trip != null;
      if (!hadTrip) {
        final id = await Trips.current();
        if (id != null) {
          await _openTrip(id);
          _toast('계정에 저장된 여행 지도를 불러왔어요.');
        } else {
          _toast('로그인했어요. 아직 저장된 지도가 없어서, 새 여행 지도를 만들어 주세요.');
        }
      } else {
        await _loadTrips();
        await _loadPins();
      }
      if (mounted) setState(() {});
    } catch (_) {
      _toast('계정에 지도를 저장하지 못했어요. 잠시 뒤 다시 열어 주세요.');
    }
  }

  Future<void> _login(String from) async {
    if (await showLogin(context, from: from)) _toast('로그인했어요. 이제 다른 기기에서도 이 지도를 열 수 있어요.');
  }

  // 회원 탈퇴: 계정과 계정에 연결한 지도 목록을 지움. 이 기기에 있는 지도는 남음
  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('회원 탈퇴할까요?'),
        content: const Text('계정과 계정에 저장한 지도 목록이 지워져요. 이 기기에 있는 지도는 그대로 남고, '
            '친구 지도에 담은 곳은 "탈퇴한 사용자"로 표시돼요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('탈퇴하기')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final token = await Account.idToken();
      if (token != null) await _api.deleteMe(token);
      Track.log('account_delete', screen: 'drawer');
      await Account.signOut();
      _toast('탈퇴했어요. 그동안 써 주셔서 고마워요.');
    } catch (_) {
      _toast('탈퇴하지 못했어요. 잠시 뒤 다시 하거나 pinchecktrip@gmail.com으로 알려 주세요.');
    }
  }

  Future<void> _logout() async {
    Track.log('logout', screen: 'drawer');
    await Account.signOut();
    _toast('로그아웃했어요. 이 기기에 있던 지도는 그대로 남아 있어요.');
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      _nickname = prefs.getString('nickname');
      _onboarded = prefs.getBool('onboarded') ?? false;
      // 이름은 바뀔 수 있어서, 저장한 사람은 기기마다 만든 id로 구분
      _memberId = prefs.getString('member_id');
      if (_memberId == null) {
        // 초기화한 적 있는 기기(데모·촬영용)는 dev로 시작해서 분석에서 빠지게 함
        final dev = prefs.getBool('dev') ?? false;
        _memberId = (dev ? 'dev' : '') + List.generate(8, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
        await prefs.setString('member_id', _memberId!);
      }
      await Track.start(_memberId!);
      // 웹에서 카카오 로그인 화면을 거쳐 돌아온 경우
      try {
        if (await Account.finishKakaoRedirect(_api)) _toast('카카오로 로그인했어요.');
      } catch (e) {
        _toast(Account.message(e) ?? '카카오 로그인을 마치지 못했어요.');
      }
      Track.log('open', screen: 'app', value: invitedMapId() == null ? 'direct' : 'invited');
      final invited = invitedMapId();
      if (invited != null && await _api.getMap(invited) != null) {
        await Trips.open(invited);
        _toast('친구 여행 지도에 들어왔어요. 같이 담아 보세요.');
      }
      final id = await Trips.current();
      if (id != null) await _openTrip(id);
      await listenShared(_onShared);
    } catch (e) {
      _error = '서버에 연결하지 못했어요 ($apiUrl)\n$e';
    }
    if (mounted) setState(() => _loading = false);
    _started = true;
    if (_syncLater) {
      _syncLater = false;
      await _afterLogin();
    }
  }

  Future<void> _openTrip(String id) async {
    final m = await _api.getMap(id);
    if (m == null) {
      await Trips.forget(id);
      final next = await Trips.current();
      if (next != null) await _openTrip(next);
      return;
    }
    await Trips.open(id);
    _trip = TripMap.fromJson(m);
    _filter = null;
    _bubble = null;
    await _loadPins();
    await _loadTrips();
    if (_nickname == null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askNickname());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterOpen());
  }

  Future<void> _loadTrips() async {
    final list = <TripMap>[];
    for (final id in await Trips.all()) {
      try {
        final m = await _api.getMap(id);
        if (m != null) list.add(TripMap.fromJson(m));
      } catch (_) {}
    }
    if (mounted) setState(() => _trips = list);
  }

  Future<void> _loadPins() async {
    final data = await _api.listPins(_trip!.id);
    if (!mounted) return;
    setState(() => _pins = [for (final p in data) Pin.fromJson(Map<String, dynamic>.from(p))]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sheetCtl.isAttached && _sheetCtl.size <= 0.6) {
        _sheetCtl.animateTo(_sheetNow, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  // 지도를 열면: 친구가 새로 담은 곳이 있으면 말풍선, 출발 하루 전이면 핀체크인 팝업
  Future<void> _afterOpen() async {
    final trip = _trip;
    if (trip == null || !mounted) return;
    await _showFriendNews();
    final today = isoDate(DateTime.now());
    final checked = _pins.any((p) => p.checkedAt != null);
    if (trip.isCheckInDay() && !checked && _pins.isNotEmpty && !await Trips.popupShown(trip.id, today)) {
      await Trips.markPopup(trip.id, today);
      Track.log('popup_shown', screen: 'home', mapId: trip.id);
      if (mounted) await _checkInPopup();
    }
  }

  Future<void> _showFriendNews() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'seen_${_trip!.id}';
    final seen = DateTime.tryParse(prefs.getString(key) ?? '');
    await prefs.setString(key, DateTime.now().toIso8601String());
    if (seen == null) return;
    final news = _pins
        .where((p) => p.createdAt != null && p.createdAt!.isAfter(seen) && !_mine(p))
        .toList()
      ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    if (news.isEmpty || !news.first.hasPosition) return;
    setState(() => _bubble = news.first);
    Track.log('friend_news', screen: 'home', mapId: _trip!.id, value: news.length);
    await Future.delayed(const Duration(milliseconds: 600));
    await _map.currentState?.focus(news.first);
  }

  // 친구가 하루 안에 담은 곳은 NEW 표시
  bool _isNew(Pin p) {
    final t = p.createdAt;
    return t != null && !_mine(p) && DateTime.now().difference(t).inHours < 24;
  }

  void _onShared(String url) {
    if (_trip == null) {
      _pendingUrl = url;
      _toast('먼저 여행 지도를 만들어 주세요. 만들면 바로 담아 드릴게요.');
      return;
    }
    _openFind(url);
  }

  void _toast(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<String?> _askText(String title, String hint, {String? initial}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('확인')),
        ],
      ),
    );
  }

  // 같이 쓰는 지도에서 누가 담았는지 보이게 이름을 한 번 받아 둠
  // 처음 물을 때는 로그인도 같이 보여 줘서, 로그인하면 계정 이름을 그대로 씀
  Future<void> _askNickname() async {
    String? name;
    final account = Account.user?.displayName?.trim();
    if (_nickname == null && account != null && account.isNotEmpty) {
      name = account;
    } else if (_nickname == null && Account.user == null) {
      final r = await showNameOrLogin(context);
      if (r is String) {
        name = r;
      } else if (r == true) {
        final n = Account.user?.displayName?.trim();
        name = (n != null && n.isNotEmpty) ? n : await _askText('지도에 보일 내 이름', '예: 홍길동');
      }
    } else {
      name = await _askText('지도에 보일 내 이름', '예: 홍길동', initial: _nickname);
    }
    if (name == null || name.isEmpty || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nickname', name);
    setState(() => _nickname = name);
    if (_trip != null && _memberId != null) {
      try {
        await _api.setMember(_trip!.id, _memberId!, name);
        final user = Account.user;
        if (user != null) {
          await user.updateDisplayName(name);
          await _api.setMember(_trip!.id, user.uid, name);
        }
        await _loadPins();
      } catch (_) {
        _toast('이름을 지도에 반영하지 못했어요.');
      }
    }
  }

  Future<void> _copyInvite() async {
    if (_trip == null) return;
    await Clipboard.setData(ClipboardData(text: inviteLink(_trip!.id)));
    Track.log('invite_copy', screen: 'home', mapId: _trip!.id, value: _tour == 'invite' ? 'tour' : null);
    _toast('초대 링크를 복사했어요. 같이 갈 친구에게 보내 주세요.');
    if (_tour == 'invite') _tourTo('checkin');
  }

  Future<void> _joinMap() async {
    final text = await _askText('초대받은 지도 열기', '친구가 보낸 링크나 지도 코드');
    if (text == null || text.isEmpty) return;
    final id = parseMapCode(text);
    if (id == null || await _api.getMap(id) == null) {
      _toast('지도를 찾지 못했어요. 링크를 다시 확인해 주세요.');
      return;
    }
    await _openTrip(id);
    Track.log('join_map', screen: 'drawer', mapId: id);
    _toast('친구 여행 지도에 들어왔어요.');
  }

  Future<void> _newTrip() async {
    final trip = await Navigator.push<TripMap>(
      context,
      MaterialPageRoute(builder: (_) => CreatePage(api: _api)),
    );
    if (trip == null) return;
    Track.log('map_created', screen: 'create', mapId: trip.id, value: trip.checkOn == null ? 'checkin_default' : 'checkin_custom');
    if (trip.departOn != null) Track.log('depart_set', screen: 'create', mapId: trip.id);
    setState(() => _loading = true);
    await _openTrip(trip.id);
    setState(() => _loading = false);
    final url = _pendingUrl;
    _pendingUrl = null;
    if (url != null) _openFind(url);
  }

  Future<void> _setDepart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 7)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
      helpText: '출발일',
    );
    if (picked == null || _trip == null) return;
    final m = await _api.editMap(_trip!.id, {'depart_on': isoDate(picked)});
    Track.log('depart_set', screen: 'home', mapId: _trip!.id);
    setState(() => _trip = TripMap.fromJson(m));
    _loadTrips();
  }

  // 위쪽 탭에서 여행 기간 바꾸기. 핀체크인 결과가 있으면 새 기간으로 다시 하도록 안내
  Future<void> _editPeriod() async {
    final trip = _trip;
    if (trip == null) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = trip.departOn != null && !trip.departOn!.isBefore(today) ? trip.departOn! : today.add(const Duration(days: 7));
    final end = trip.returnOn != null && !trip.returnOn!.isBefore(start) ? trip.returnOn! : start;
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: start, end: end),
      firstDate: today,
      lastDate: DateTime(now.year + 2),
      helpText: '여행 기간',
    );
    if (picked == null || !mounted) return;
    String? day(DateTime? d) => d == null ? null : isoDate(d);
    if (isoDate(picked.start) == day(trip.departOn) && isoDate(picked.end) == day(trip.returnOn)) return;
    final fields = <String, dynamic>{'depart_on': isoDate(picked.start), 'return_on': isoDate(picked.end)};
    // 직접 정한 핀체크인 날이 새 출발일 이후가 되면 기본값(하루 전)으로 되돌림
    if (trip.checkOn != null && !trip.checkOn!.isBefore(picked.start)) fields['check_on'] = null;
    final m = await _api.editMap(trip.id, fields);
    Track.log('period_change', screen: 'home', mapId: trip.id, value: '${isoDate(picked.start)}~${isoDate(picked.end)}');
    if (!mounted) return;
    setState(() => _trip = TripMap.fromJson(m));
    _loadTrips();
    if (!_pins.any((p) => p.verdict != Verdict.unchecked)) {
      _toast('여행 기간을 바꿨어요.');
      return;
    }
    final again = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('여행 기간이 바뀌었어요.'),
        content: const Text('지금 보이는 핀체크인 결과는 이전 기간 기준이에요. 새 기간으로 다시 확인할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('나중에')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('다시 핀체크인')),
        ],
      ),
    );
    Track.log('period_recheck', screen: 'home', mapId: trip.id, value: again == true ? 'yes' : 'later');
    if (again == true && mounted) _checkIn();
  }

  Future<void> _setCheckIn() async {
    final trip = _trip;
    final depart = trip?.departOn;
    if (trip == null || depart == null) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayBefore = depart.subtract(const Duration(days: 1));
    final last = dayBefore.isBefore(today) ? today : dayBefore;
    final picked = await showDatePicker(
      context: context,
      initialDate: trip.checkInDate!.isBefore(today) ? today : trip.checkInDate!,
      firstDate: today,
      lastDate: last,
      helpText: '핀체크인할 날',
    );
    if (picked == null) return;
    final m = await _api.editMap(trip.id, {'check_on': isoDate(picked) == isoDate(dayBefore) ? null : isoDate(picked)});
    Track.log('checkin_date', screen: 'home', mapId: trip.id, value: depart.difference(picked).inDays);
    setState(() => _trip = TripMap.fromJson(m));
    _loadTrips();
  }

  // 데모·화면 촬영용: 이 기기에 저장된 것(지도 목록, 이름, 온보딩 본 기록)을 지우고 처음 들어온 상태로
  // 서버에 있는 지도는 지우지 않음
  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('처음부터 다시 할까요?'),
        content: const Text('이 기기에 저장된 여행 지도 목록, 이름, 기록을 모두 지우고 처음 화면으로 돌아가요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('초기화')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Track.log('reset', screen: 'drawer');
    await Account.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('dev', true);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomePage()),
      (_) => false,
    );
  }

  Future<void> _openFind([String? url]) async {
    if (_trip == null) return;
    final guide = url == null && _guideUrl != null;
    Track.log('find_open', screen: 'home', mapId: _trip!.id,
        value: url == null ? (guide ? 'plus_sample' : 'plus_button') : 'share');
    if (guide) setState(() => _guideUrl = null);
    if (_nickname == null) await _askNickname();
    if (!mounted) return;
    final saved = await Navigator.push<(int, String, bool)>(
      context,
      MaterialPageRoute(
        builder: (_) => FindPage(
          api: _api,
          mapId: _trip!.id,
          trips: _trips,
          url: url,
          by: _nickname,
          byId: _byId,
          guide: guide,
        ),
      ),
    );
    if (saved == null || saved.$1 == 0) return;
    final (n, mapId, sample) = saved;
    Track.log('saved', screen: 'find', mapId: mapId, value: '$n/${sample ? 'sample' : 'own'}');
    // 다른 지도에 담았으면 그 지도로 넘어가서 바로 보여 줌
    if (mapId != _trip!.id) {
      await _openTrip(mapId);
    } else {
      await _loadPins();
    }
    final name = _trip?.name ?? '여행 지도';
    _toast('$name에 $n곳을 담았어요.');
    // 예시 영상을 처음 담았을 때만 목록과 지도를 둘러보게 함 (건너뛰어도 다시 안 띄움)
    final prefs = await SharedPreferences.getInstance();
    if (sample && !(prefs.getBool('tour_done') ?? false) && !(prefs.getBool('keep_shown') ?? false) && mounted) {
      await prefs.setBool('tour_done', true);
      _sawCard = false;
      _sawPin = false;
      _tourTo('sheet');
    }
  }

  Future<void> _openDetail(Pin p, [String from = 'card']) async {
    Track.log('detail_open', screen: 'home', mapId: _trip?.id, value: from);
    setState(() => _bubble = null);
    final result = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(
          pin: p,
          trip: _trip,
          onRemove: () => _api.deletePin(_trip!.id, p.id),
          onConfirm: () => _api.confirmPin(_trip!.id, p.id),
          onEditTodo: (todo) => _api.updateTodo(_trip!.id, p.id, todo),
        ),
      ),
    );
    if (result == true && mounted) {
      _toast('${p.name}을(를) 지도에서 뺐어요.');
    } else if (result == 'confirmed' && mounted) {
      _toast('${p.name}을(를) 갈 수 있는 곳으로 바꿨어요.');
    }
    // 상세 화면에서 이유를 고쳤을 수도 있어서 항상 다시 불러옴
    if (mounted) await _loadPins();
    if (_tour == null || !mounted) return;
    if (from == 'card') {
      _sawCard = true;
    } else {
      _sawPin = true;
    }
    if (_sawCard && _sawPin) {
      // 카드와 핀을 다 봤으면 친구 초대로
      if (_sheetCtl.isAttached) {
        _sheetCtl.animateTo(_sheetStart, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
      _tourTo('invite');
    } else if (!_sawPin) {
      // 카드를 봤으면 목록을 내리고 지도 핀을 눌러 보게
      if (_sheetCtl.isAttached) {
        _sheetCtl.animateTo(_sheetStart, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
      _tourTo('pin');
    } else {
      _tourTo('sheet');
    }
  }

  Future<void> _checkIn() async {
    if (_trip == null || _pins.isEmpty) return;
    Track.log('checkin_start', screen: 'home', mapId: _trip!.id, value: _pins.length);
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CheckInPage(api: _api, trip: _trip!, pins: _pins)),
    );
    await _loadPins();
    if (done == true) setState(() => _filter = null);
    // 둘러보기 마지막(핀체크인 미리 해 보기)을 마치면 계속 쓰기 안내
    if (_tour == 'checkin' && mounted) {
      _tourTo(null);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('keep_shown', true);
      if (mounted) await showKeepUsing(context, from: 'after_sample');
    }
  }

  String _whenText(int left) => switch (left) {
        0 => '오늘',
        1 => '내일',
        _ => '$left일 뒤',
      };

  Future<void> _checkInPopup() {
    final trip = _trip!;
    return showDialog(
      context: context,
      builder: (ctx) => PointerInterceptor(
        child: Dialog(
        backgroundColor: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: Brand.main,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: const Row(
                children: [
                  Expanded(
                    child: Text('PIN CHECK-IN', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2)),
                  ),
                  Icon(Icons.flight_rounded, color: Colors.white, size: 20),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
              child: Column(
                children: [
                  BigStamp(date: trip.checkInDate, width: 140),
                  const SizedBox(height: 8),
                  Text(
                    '${_whenText(trip.daysLeft()!)} ${trip.departOn!.month}월 ${trip.departOn!.day}일 출발 · ${trip.name}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Brand.sub, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  const Text('핀체크인할 시간이에요.', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    '저장한 ${_pins.length}곳이 아직 그대로인지\n떠나기 전에 한 번에 확인해 드려요.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF4A5068), height: 1.6),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Track.log('popup_go', screen: 'popup', mapId: trip.id);
                        _checkIn();
                      },
                      child: const Text('핀체크인하고 도장 받기'),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Track.log('popup_later', screen: 'popup', mapId: trip.id);
                      Navigator.pop(ctx);
                    },
                    child: const Text('나중에 할게요', style: TextStyle(color: Brand.sub)),
                  ),
                  const Text('가게마다 홈페이지와 지도를 보고 1분 안에 끝나요.',
                      style: TextStyle(color: Color(0xFF9AA0B4), fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_onboarded) {
      return Onboarding(onDone: () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('onboarded', true);
        setState(() => _onboarded = true);
      });
    }
    if (_error != null) return _errorView();
    if (_trip == null) {
      Track.once('start_view', 'view', screen: 'start');
      return _startView();
    }

    final h = MediaQuery.of(context).size.height;
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      key: _scaffold,
      drawer: PointerInterceptor(
        child: PassportDrawer(
        nickname: _nickname,
        account: Account.method,
        trips: _trips,
        currentId: _trip?.id,
        onOpen: (t) async {
          _scaffold.currentState?.closeDrawer();
          await _openTrip(t.id);
        },
        onNew: () {
          _scaffold.currentState?.closeDrawer();
          _newTrip();
        },
        onInvite: () {
          _scaffold.currentState?.closeDrawer();
          _copyInvite();
        },
        onJoin: () {
          _scaffold.currentState?.closeDrawer();
          _joinMap();
        },
        onRename: () {
          _scaffold.currentState?.closeDrawer();
          _askNickname();
        },
        onKeep: () {
          _scaffold.currentState?.closeDrawer();
          showKeepUsing(context, from: 'drawer');
        },
        onLogin: () {
          _scaffold.currentState?.closeDrawer();
          _login('drawer');
        },
        onLogout: () {
          _scaffold.currentState?.closeDrawer();
          _logout();
        },
        onDeleteAccount: () {
          _scaffold.currentState?.closeDrawer();
          _deleteAccount();
        },
        onReset: () {
          _scaffold.currentState?.closeDrawer();
          _reset();
        },
        ),
      ),
      body: Coach(
        // 예시 안내와 둘러보기 중에는 안내하는 곳만 누를 수 있게
        block: _guideUrl != null || _tour != null,
        holes: _tour == 'pin' && _sheet <= 0.6 ? [_mapAreaKey] : null,
        onSkip: () {
          Track.log('tour', screen: 'home', mapId: _trip?.id, value: 'skip_${_tour ?? 'plus'}');
          setState(() {
            _guideUrl = null;
            _tour = null;
          });
        },
        tips: [
          if (_guideUrl != null && _sheet <= 0.6) (_fabKey, '예시 링크를 복사했어요.\n+ 를 눌러 붙여넣어 보세요.'),
          if (_tour == 'sheet' && _sheet <= 0.6) (_handleKey, '위로 올리면 담은 곳을 모아 볼 수 있어요.'),
          if ((_tour == 'sheet' || _tour == 'card') && _sheet > 0.6 && _pins.isNotEmpty)
            (_firstCardKey, '카드를 누르면 할 일과 영상 속 그 장면을 볼 수 있어요.'),
          if (_tour == 'pin' && _sheet <= 0.6) (_mapAnchorKey, '지도의 핀도 눌러 보세요.\n누가 왜 담았는지 바로 보여요.'),
          if (_tour == 'invite') (_inviteKey, '친구를 초대해서 다음 여행을 같이 계획해 보세요.\n누르면 초대 링크가 복사돼요.'),
          if (_tour == 'checkin' && _sheet <= 0.6)
            (_tryCheckKey, '출발 전날 하는 핀체크인을 지금 미리 해 보세요.\n담은 곳이 아직 그대로인지 확인해요.'),
        ],
        child: Stack(
        children: [
          Positioned.fill(
            child: PinMap(
              key: _map,
              pins: _pins,
              onPinTap: (p) => _openDetail(p, 'map_pin'),
              onMapTap: () => setState(() => _bubble = null),
              topPadding: top + 80,
              bottomPadding: h * _sheetNow,
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            top: top + 12,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: PointerInterceptor(child: _topBar()),
              ),
            ),
          ),
          if (_bubble != null && _sheet <= _sheetNow + 0.02) _bubbleView(h, top),
          // 핀 안내 때 누를 수 있게 열어 둘 지도 영역
          Positioned(
            left: 0,
            right: 0,
            top: top + 90,
            height: max(0.0, h * (1 - _sheetNow) - top - 90),
            child: IgnorePointer(child: SizedBox(key: _mapAreaKey)),
          ),
          // 핀 안내 말풍선을 붙일 지도 가운데 점
          Positioned(
            left: MediaQuery.of(context).size.width / 2 - 1,
            top: top + 80 + (h * (1 - _sheetNow) - top - 80) / 2,
            child: SizedBox(key: _mapAnchorKey, width: 2, height: 2),
          ),
          Positioned(
            right: 18,
            bottom: h * _sheet + 16,
            child: AnimatedOpacity(
              opacity: _sheet > 0.6 ? 0 : 1,
              duration: const Duration(milliseconds: 150),
              child: PointerInterceptor(
                child: FloatingActionButton(
                key: _fabKey,
                tooltip: '링크로 담기',
                backgroundColor: Brand.button,
                foregroundColor: Colors.white,
                  onPressed: _sheet > 0.6 ? null : () => _openFind(),
                  child: const Icon(Icons.add_rounded, size: 28),
                ),
              ),
            ),
          ),
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (n) {
              setState(() => _sheet = n.extent);
              if (n.extent > 0.6) Track.once('sheet_${_trip?.id}', 'sheet_open', screen: 'home', mapId: _trip?.id);
              return false;
            },
            child: DraggableScrollableSheet(
              controller: _sheetCtl,
              initialChildSize: _sheetStart,
              minChildSize: 0.16,
              maxChildSize: 0.92,
              snap: true,
              snapSizes: const [_sheetStart],
              builder: (_, scroll) => PointerInterceptor(child: _sheetView(scroll)),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _topBar() {
    final trip = _trip!;
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0x331A1F36),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            // 여행 지도 목록과 메뉴가 있는 서랍. 메뉴라는 게 바로 보이게 줄 세 개 아이콘으로
            IconButton.filledTonal(
              tooltip: '메뉴',
              style: IconButton.styleFrom(backgroundColor: Brand.soft, foregroundColor: Brand.main),
              onPressed: () {
                Track.log('drawer_open', screen: 'home', mapId: _trip?.id);
                _scaffold.currentState?.openDrawer();
              },
              icon: const Icon(Icons.menu_rounded),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                onTap: () => _scaffold.currentState?.openDrawer(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(trip.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        const Icon(Icons.expand_more_rounded, color: Brand.sub, size: 20),
                      ],
                    ),
                    // 기간을 누르면 여행 기간을 바꿀 수 있음
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _editPeriod,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(trip.period,
                                overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.edit_calendar_rounded, color: Brand.main, size: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton.outlined(
              key: _inviteKey,
              tooltip: '친구 초대',
              style: IconButton.styleFrom(side: const BorderSide(color: Brand.line), foregroundColor: Brand.main),
              onPressed: _copyInvite,
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
            const SizedBox(width: 4),
            _profileButton(),
          ],
        ),
      ),
    );
  }

  // 오른쪽 위 프로필: 로그인 전에는 로그인 창, 로그인 후에는 내 계정 창
  Widget _profileButton() {
    final user = Account.user;
    final name = (user?.displayName?.trim().isNotEmpty ?? false) ? user!.displayName!.trim() : _nickname;
    final initial = Text(
      (name == null || name.isEmpty) ? '나' : name.characters.first,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
    );
    return Tooltip(
      message: user == null ? '로그인 · 회원가입' : '내 계정',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          Track.log('profile_open', screen: 'home', value: user == null ? 'guest' : 'member');
          user == null ? _login('profile') : _accountSheet();
        },
        child: user == null
            ? Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Brand.line)),
                child: const Icon(Icons.person_outline_rounded, color: Brand.main),
              )
            : CircleAvatar(
                radius: 20,
                backgroundColor: Brand.main,
                child: user.photoURL == null
                    ? initial
                    : ClipOval(
                        child: Image.network(user.photoURL!,
                            width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => initial),
                      ),
              ),
      ),
    );
  }

  Future<void> _accountSheet() async {
    final user = Account.user;
    if (user == null) return;
    final pick = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(22, 18, 22, 18 + MediaQuery.of(sheet).viewPadding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_nickname ?? user.displayName ?? '내 계정', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('${Account.method} 계정으로 로그인됨', style: const TextStyle(color: Brand.sub)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_rounded, color: Brand.main),
              title: const Text('지도에 보일 이름 바꾸기'),
              onTap: () => Navigator.pop(sheet, 'name'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout_rounded, color: Brand.sub),
              title: const Text('로그아웃'),
              onTap: () => Navigator.pop(sheet, 'logout'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_remove_outlined, color: Brand.sub),
              title: const Text('회원 탈퇴', style: TextStyle(color: Brand.sub)),
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (pick) {
      case 'name':
        await _askNickname();
      case 'logout':
        await _logout();
      case 'delete':
        await _deleteAccount();
    }
  }

  // 친구가 새로 담은 곳: 지도 가운데로 옮긴 핀 바로 위에 띄움
  Widget _bubbleView(double h, double top) {
    final p = _bubble!;
    final mapTop = top + 80;
    final pinY = mapTop + (h * (1 - _sheetNow) - mapTop) / 2;
    return Positioned(
      left: 20,
      right: 20,
      bottom: h - pinY + 44,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: PointerInterceptor(
            child: Material(
            color: Colors.white,
            elevation: 6,
            shadowColor: const Color(0x401A1F36),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _openDetail(p, 'bubble'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _Avatar(name: p.savedBy ?? '친구', size: 26),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${p.savedBy ?? '친구'}님이 담았어요.')),
                        Text(savedDay(p.createdAt), style: const TextStyle(color: Brand.sub, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (p.place != null) Text(p.place!, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                    Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                    if (p.headline.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Brand.soft, borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('가고 싶은 이유',
                                style: TextStyle(color: Brand.main, fontSize: 11, fontWeight: FontWeight.w600)),
                            Text(p.headline, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            if (p.todo != null && p.reasons.isNotEmpty)
                              Text('“${p.reasons.first}”',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFF4A5068), fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('원본 영상 보기 ›',
                            style: TextStyle(color: Brand.main, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ),
        ),
      ),
    );
  }

  // 웹에서는 마우스로 끌기 어려워서 손잡이를 눌러도 펼치고 접히게 함
  void _toggleSheet() {
    if (!_sheetCtl.isAttached) return;
    final open = _sheetCtl.size > _sheetNow + 0.05;
    _sheetCtl.animateTo(open ? _sheetNow : 0.92,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  Widget _sheetView(ScrollController scroll) {
    final trip = _trip!;
    final checked = _pins.where((p) => p.checkedAt != null).toList();
    final shown = _filter == null ? _pins : _pins.where((p) => p.verdict == _filter).toList();
    final names = <String>{
      for (final p in _pins)
        for (final n in (p.savedBy ?? '').split(', '))
          if (n.isNotEmpty) n,
    };

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x141A1F36), blurRadius: 24, offset: Offset(0, -6))],
      ),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          final max = n.metrics.maxScrollExtent;
          if (max > 0) {
            final step = (n.metrics.pixels / max * 4).floor().clamp(0, 4) * 25;
            if (step > 0) Track.once('scroll_${_trip?.id}_$step', 'scroll', screen: 'home', mapId: _trip?.id, value: step);
          }
          return false;
        },
        child: ListView(
        controller: scroll,
        // 넓은 화면(웹)에서는 가운데 640px 안에만 보여 줌
        padding: EdgeInsets.fromLTRB(
          max(18, (MediaQuery.of(context).size.width - 640) / 2),
          10,
          max(18, (MediaQuery.of(context).size.width - 640) / 2),
          32,
        ),
        children: [
          GestureDetector(
            key: _handleKey,
            behavior: HitTestBehavior.opaque,
            onTap: _toggleSheet,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(3)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (trip.city != null) Text(trip.city!, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                    Text('저장한 곳 ${_pins.length}곳', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              for (final (i, n) in names.take(4).indexed)
                Transform.translate(offset: Offset(-8.0 * i, 0), child: _Avatar(name: n, size: 30, index: i)),
            ],
          ),
          const SizedBox(height: 14),
          _tripCard(trip, checked),
          const SizedBox(height: 12),
          if (_pins.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(0, 20, 0, 14),
              child: Text(
                '아직 담은 곳이 없어요.\n여행 영상 링크를 + 버튼에 넣거나, 예시 영상으로 먼저 해 보세요.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.sub, height: 1.6),
              ),
            ),
            for (final s in samples)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 52)),
                  onPressed: () async {
                    // 링크만 건네고, 붙여넣기부터는 사용자가 직접 해 봄
                    await Clipboard.setData(ClipboardData(text: s.url));
                    Track.log('sample_copy', screen: 'home', mapId: _trip?.id, value: s.label);
                    setState(() => _guideUrl = s.url);
                    _toast('예시 영상 링크를 복사했어요.');
                  },
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  label: Text('예시로 해 보기 · ${s.label}'),
                ),
              ),
          ],
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KeyedSubtree(
                key: p == shown.first ? _firstCardKey : null,
                child: _PinCard(
                  pin: p,
                  onTap: () => _openDetail(p),
                  checkInDate: trip.checkInDate,
                  isNew: _isNew(p),
                ),
              ),
            ),
        ],
        ),
      ),
    );
  }

  // 둘러보기 중 핀체크인을 출발일과 상관없이 미리 해 보는 카드
  Widget _tryCheckCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Brand.main, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PIN CHECK-IN', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1)),
          const SizedBox(height: 2),
          const Text('핀체크인 미리 해 보기',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          SizedBox(
            key: _tryCheckKey,
            width: double.infinity,
            child: FilledButton(onPressed: _checkIn, child: const Text('지금 핀체크인하고 도장 받기')),
          ),
        ],
      ),
    );
  }

  Widget _tripCard(TripMap trip, List<Pin> checked) {
    if (_tour == 'checkin') return _tryCheckCard();
    // 출발일이 없으면 핀체크인 날을 정할 수 없어서 결과가 있어도 먼저 물어봄
    if (trip.departOn == null) {
      return Column(
        children: [
          _infoCard(
            badge: '출발일',
            badgeValue: '?',
            title: '출발일을 정해 주세요.',
            body: '출발 하루 전에 저장한 곳이 아직 그대로인지 한 번에 확인해 드려요.',
            action: TextButton(onPressed: _setDepart, child: const Text('정하기')),
          ),
          if (checked.isNotEmpty) ...[const SizedBox(height: 12), _checkedSummary(checked)],
        ],
      );
    }
    if (checked.isNotEmpty) return _checkedSummary(checked);
    return _beforeCheck(trip);
  }

  Widget _checkedSummary(List<Pin> checked) {
    final last = checked.map((p) => p.checkedAt!).reduce((a, b) => a.isAfter(b) ? a : b);
    final fresh = _pins.where((p) => p.checkedAt == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${last.month}월 ${last.day}일 핀체크인을 마쳤어요.',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            // 핀체크인은 몇 번이고 다시 할 수 있음
            if (fresh > 0)
              TextButton(onPressed: _checkIn, child: Text('새로 담은 $fresh곳 확인'))
            else
              TextButton.icon(
                onPressed: () {
                  Track.log('checkin_again', screen: 'home', mapId: _trip?.id);
                  _checkIn();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('다시 핀체크인'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterChip(null, '전체 ${_pins.length}'),
              for (final v in [Verdict.ok, Verdict.issue, Verdict.unknown])
                _filterChip(v, '${verdictLabel(v)} ${_pins.where((p) => p.verdict == v).length}'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _beforeCheck(TripMap trip) {
    final left = trip.daysLeft()!;
    if (trip.isCheckInDay() && _pins.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Brand.main, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('D-$left · ${koreanDate(trip.departOn!)} 출발',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 2),
            const Text('오늘 핀체크인하는 날',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _checkIn, child: const Text('핀체크인하고 도장 받기')),
            ),
          ],
        ),
      );
    }
    final checkIn = trip.checkInDate!;
    return _infoCard(
      badge: '출발',
      badgeValue: left < 0 ? '여행 중' : 'D-$left',
      title: '${koreanDate(trip.departOn!)} 출발',
      body: left < 0
          ? '즐거운 여행 되세요.'
          : '${checkIn.month}월 ${checkIn.day}일 핀체크인 · 저장한 곳이 아직 그대로인지 한 번에 확인하는 날',
      action: left < 0 ? null : TextButton(onPressed: _setCheckIn, child: const Text('날짜 바꾸기')),
    );
  }

  Widget _infoCard({
    required String badge,
    required String badgeValue,
    required String title,
    required String body,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Brand.line),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(badge, style: const TextStyle(color: Brand.sub, fontSize: 11)),
                FittedBox(
                  child: Text(badgeValue,
                      style: const TextStyle(color: Brand.main, fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: Brand.sub, fontSize: 12, height: 1.5)),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }

  Widget _filterChip(Verdict? v, String label) {
    final selected = _filter == v;
    final color = v == null ? Brand.main : verdictColors[v]!;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) {
          Track.log('filter', screen: 'home', mapId: _trip?.id, value: v?.name ?? 'all');
          setState(() => _filter = v);
        },
        labelStyle: TextStyle(color: selected ? Colors.white : color, fontWeight: FontWeight.w600, fontSize: 13),
        selectedColor: color,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? color : Brand.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _startView() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Spacer(),
                  Container(
                    width: 220,
                    height: 290,
                    decoration: const BoxDecoration(
                      color: Brand.main,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(6),
                        bottomLeft: Radius.circular(6),
                        topRight: Radius.circular(22),
                        bottomRight: Radius.circular(22),
                      ),
                      boxShadow: [BoxShadow(color: Color(0x470047AB), blurRadius: 40, offset: Offset(0, 18))],
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('PASSPORT', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 3)),
                        SizedBox(height: 18),
                        Text('PinCheck', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
                        SizedBox(height: 14),
                        Icon(Icons.where_to_vote_outlined, color: Colors.white, size: 56),
                        SizedBox(height: 14),
                        Text('출발 전에 한 번 더', style: TextStyle(color: Colors.white, fontSize: 13)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 36),
                  const Text('저장한 곳,\n아직 그대로일까요?',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.4)),
                  const SizedBox(height: 10),
                  const Text('영상에서 본 곳을 지도에 담고\n떠나기 전에 지금도 가능한지 확인해요.',
                      textAlign: TextAlign.center, style: TextStyle(color: Brand.sub, height: 1.6)),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: _newTrip, child: const Text('새 여행 지도 만들기')),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(onPressed: _joinMap, child: const Text('친구에게 받은 초대로 들어가기')),
                  ),
                  // 다른 기기에서 쓰던 사람은 여행 정보를 다시 적지 않고 바로 불러옴. 로그인한 뒤에는 숨김
                  if (Account.user == null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => showLogin(context, from: 'start'),
                        child: const Text('로그인'),
                      ),
                      const Text('·', style: TextStyle(color: Brand.sub)),
                      TextButton(
                        onPressed: () => showLogin(context, from: 'start', signUp: true),
                        child: const Text('회원가입'),
                      ),
                    ],
                  ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorView() {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 48, color: Brand.sub),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _start, child: const Text('다시 연결하기')),
            ],
          ),
        ),
      ),
    );
  }
}

// 친구가 "여기 가자"고 건네는 카드처럼: 누가 담았는지 → 가게와 할 일 → 영상 속 한마디 → 그 장면 보기
class _PinCard extends StatelessWidget {
  const _PinCard({required this.pin, required this.onTap, this.checkInDate, this.isNew = false});

  final Pin pin;
  final VoidCallback onTap;
  final DateTime? checkInDate;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final p = pin;
    final checked = p.verdict != Verdict.unchecked;
    final where = [p.place, categoryLabel(p.category)].whereType<String>().join(' · ');
    final quote = p.todo != null && p.reasons.isNotEmpty ? p.reasons.first : null;
    final video = videoLink(p.sourceUrl, p.timeSec);
    final t = canJumpInVideo(p.sourceUrl) ? p.timeSec : null;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Brand.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.savedBy != null)
                Row(
                  children: [
                    _Avatar(name: p.savedBy!, size: 24),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: p.savedBy, style: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w600)),
                          TextSpan(text: '님이 담았어요 · ${savedDay(p.createdAt)}'),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Brand.sub, fontSize: 13),
                      ),
                    ),
                    if (isNew)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: Brand.button, borderRadius: BorderRadius.circular(6)),
                        child: const Text('NEW',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (where.isNotEmpty)
                          Text(where,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Brand.sub, fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                        if (p.headline.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(_todoIcon(p.category), size: 18, color: Brand.main),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(p.headline,
                                    style: const TextStyle(color: Brand.main, fontSize: 15, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  // 핀체크인 전에는 CHECK-IN 도장이 옅게 기다리고, 핀체크인하면 결과 도장이 찍힘
                  Transform.translate(
                    offset: const Offset(8, -6),
                    child: checked
                        ? BigStamp(verdict: p.verdict, date: p.checkedAt, width: 96)
                        : Opacity(opacity: 0.35, child: BigStamp(date: checkInDate, width: 96)),
                  ),
                ],
              ),
              if (quote != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: Brand.main, width: 3))),
                  child: Text('“$quote”',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF3A4058), fontSize: 14, height: 1.55)),
                ),
              ],
              if (video != null) ...[
                const SizedBox(height: 12),
                Material(
                  color: Brand.soft,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      Track.log('video_open', screen: 'card', value: p.name);
                      launchUrl(Uri.parse(video), mode: LaunchMode.externalApplication);
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_circle_fill_rounded, color: Brand.main, size: 22),
                          const SizedBox(width: 6),
                          Text(t != null && t > 2 ? '${formatTime(t)} 장면 보기' : '원본 영상 보기',
                              style: const TextStyle(color: Brand.main, fontSize: 13, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (checked && cardNote(p.checkStatus) != null) ...[
                const SizedBox(height: 10),
                // 영업 중인 곳은 할 일 확인·여행 중 쉬는 날까지 담긴 문장을 그대로 보여 줌
                Text(p.checkNote ?? cardNote(p.checkStatus)!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: verdictColors[p.verdict], fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

IconData _todoIcon(String? category) {
  return switch (category) {
    'food' || 'bar' => Icons.restaurant_rounded,
    'cafe' => Icons.local_cafe_rounded,
    'shop' => Icons.shopping_bag_rounded,
    'exhibition' || 'popup' => Icons.museum_rounded,
    'sight' => Icons.photo_camera_rounded,
    _ => Icons.flag_rounded,
  };
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.size = 30, this.index = 0});

  final String name;
  final double size;
  final int index;

  static const _colors = [Brand.main, Color(0xFF6D8196), Color(0xFF82C8E5), Brand.button];

  @override
  Widget build(BuildContext context) {
    final bg = _colors[index % _colors.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
      child: Text(
        name.isEmpty ? '?' : name.characters.first,
        style: TextStyle(color: Colors.white, fontSize: size * 0.4, fontWeight: FontWeight.w700),
      ),
    );
  }
}
