import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'candidate_tile.dart';
import 'coach.dart';
import 'models.dart';
import 'samples.dart';
import 'theme.dart';
import 'track.dart';

// 공유받은 링크나 붙여넣은 링크로 가게 후보를 찾고, 고른 곳을 지도에 담는 화면
class FindPage extends StatefulWidget {
  const FindPage({
    super.key,
    required this.api,
    required this.mapId,
    this.trips = const [],
    this.url,
    this.by,
    this.byId,
    this.guide = false,
  });

  final Api api;
  final String mapId;
  // 담을 지도를 바꿀 수 있게 내 여행 지도 목록을 받음. 기본은 지금 보는 지도
  final List<TripMap> trips;
  final String? url;
  final String? by;
  final String? byId;
  // 예시 영상 링크를 복사해 들어오면, 붙여넣기 → 가게 찾기 → 담기를 직접 해 보게 말풍선으로 안내
  final bool guide;

  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _jobId;
  List<Candidate> _candidates = [];
  final Set<int> _chosen = {};
  final _started = Stopwatch();
  late String _target = widget.mapId;
  // 안내 단계: paste(붙여넣기) → press(가게 찾기) → pick(카드 설명 + 담기) → save(담기만) → null
  String? _step;
  final _fieldKey = GlobalKey();
  final _findKey = GlobalKey();
  final _firstKey = GlobalKey();
  final _saveKey = GlobalKey();

  void _go(String? step) {
    if (step == _step) return;
    setState(() => _step = step);
    if (step != null) Track.log('guide', screen: 'find', mapId: widget.mapId, value: step);
  }

  @override
  void initState() {
    super.initState();
    _link.addListener(() {
      if (_step == 'paste' && _link.text.trim().isNotEmpty) _go('press');
    });
    if (widget.guide) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go('paste'));
    } else if (widget.url != null) {
      _link.text = widget.url!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _analyze());
    }
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final url = _link.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _candidates = [];
      _chosen.clear();
    });
    _started
      ..reset()
      ..start();
    Track.log('analyze', screen: 'find', mapId: widget.mapId,
        value: '${url.contains('instagram') ? 'instagram' : 'youtube'}/${isSample(url) ? 'sample' : 'own'}');
    try {
      final job = await widget.api.analyze(widget.mapId, url, true);
      _jobId = job['id'].toString();
      // 같은 영상을 전에 분석했으면 서버가 바로 결과를 줌
      final result = job['status'] == 'pending' ? await _waitJob(_jobId!) : job;
      if (result['status'] == 'error') {
        throw ApiError('분석하지 못했어요: ${result['error']}');
      }
      final list = [
        for (final c in result['candidates'] as List) Candidate.fromJson(Map<String, dynamic>.from(c)),
      ];
      Track.log('candidates', screen: 'find', mapId: widget.mapId, value: list.length);
      setState(() {
        _candidates = list;
        _chosen.addAll(list.where((c) => c.defaultSelected).map((c) => c.cid));
        if (list.isEmpty) _error = '영상에서 가게를 찾지 못했어요.';
      });
      if (_step != null) _go(list.isEmpty ? null : 'pick');
    } catch (e) {
      Track.log('analyze_error', screen: 'find', mapId: widget.mapId, value: e.toString().split('\n').first);
      setState(() => _error = e.toString());
    } finally {
      _started.stop();
      if (mounted) setState(() => _busy = false);
    }
  }

  // 분석은 서버 뒤에서 돌아가서 끝날 때까지 2초마다 확인
  Future<Map<String, dynamic>> _waitJob(String jobId) async {
    for (var i = 0; i < 150; i++) {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) break;
      final job = await widget.api.getJob(jobId);
      if (job['status'] != 'pending') return job;
    }
    throw ApiError('분석이 너무 오래 걸려요. 잠시 뒤 다시 해 주세요.');
  }

  Future<void> _save() async {
    if (_jobId == null || _chosen.isEmpty) return;
    if (_step != null) Track.log('guide', screen: 'find', mapId: _target, value: 'save_done');
    setState(() => _busy = true);
    try {
      await widget.api.savePins(_target, _jobId!, _chosen.toList(), by: widget.by, byId: widget.byId);
      Track.log('save_choice', screen: 'find', mapId: _target, value: '${_chosen.length}/${_candidates.length}');
      if (mounted) Navigator.pop(context, (_chosen.length, _target, isSample(_link.text)));
    } catch (e) {
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  void _toggleAll() {
    setState(() {
      if (_chosen.length == _candidates.length) {
        _chosen.clear();
      } else {
        _chosen.addAll(_candidates.map((c) => c.cid));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final showInput = _candidates.isEmpty && !_busy;
    final List<CoachTip> tips = switch (_step) {
      'paste' when showInput => [(_fieldKey, '복사한 예시 링크를 여기에 붙여넣어 보세요.\n(Ctrl+V · 길게 눌러 붙여넣기 · 오른쪽 아이콘)')],
      'press' when showInput => [(_findKey, '누르면 영상을 보고 가게와\n하고 싶었던 것을 찾아요.')],
      'pick' => [
          (_firstKey, '찾은 가게 · 하고 싶었던 것 · 영상 속 장면이에요.\n담고 싶은 곳만 체크해요.'),
          (_saveKey, '누르면 체크한 곳이 내 여행 지도에 담겨요.'),
        ],
      'save' => [(_saveKey, '누르면 체크한 곳이 내 여행 지도에 담겨요.')],
      _ => const [],
    };
    return Coach(
      tips: tips,
      child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            Track.log('find_close', screen: 'find', mapId: widget.mapId, value: _candidates.isEmpty ? 'before_result' : 'not_saved');
            Navigator.pop(context);
          },
        ),
        title: Text(_candidates.isEmpty ? '링크로 담기' : '찾은 곳 ${_candidates.length}곳'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _busy && _candidates.isEmpty
                ? _loading()
                // 카드 설명은 화면을 누르거나 스크롤하면 닫고 담기 안내만 남김
                : Listener(
                    onPointerDown: (_) {
                      if (_step == 'pick') _go('save');
                    },
                    child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (_step == 'pick' && n is ScrollUpdateNotification) _go('save');
                      return false;
                    },
                    child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      if (showInput) ..._input(),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828))),
                        ),
                      if (_candidates.isNotEmpty) ..._list(),
                    ],
                  ),
                  ),
                  ),
          ),
        ),
      ),
      bottomNavigationBar: _candidates.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.trips.length > 1) _targetPicker(),
                    SizedBox(
                      key: _saveKey,
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy || _chosen.isEmpty ? null : _save,
                        child: Text('${_chosen.length}곳 담기'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }

  // 공유로 들어오면 마지막으로 본 지도에 바로 담고, 다른 지도로 바꾸고 싶을 때만 누름
  Widget _targetPicker() {
    final current = widget.trips.firstWhere((t) => t.id == _target, orElse: () => widget.trips.first);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PopupMenuButton<String>(
        initialValue: _target,
        onSelected: (id) {
          Track.log('target_change', screen: 'find', mapId: id);
          setState(() => _target = id);
        },
        itemBuilder: (_) => [
          for (final t in widget.trips) PopupMenuItem(value: t.id, child: Text(t.name)),
        ],
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map_rounded, size: 18, color: Brand.main),
            const SizedBox(width: 6),
            Text(current.name, style: const TextStyle(color: Brand.main, fontWeight: FontWeight.w700)),
            const Text('에 담아요.', style: TextStyle(color: Brand.sub)),
            const Icon(Icons.expand_more_rounded, color: Brand.sub, size: 20),
          ],
        ),
      ),
    );
  }

  List<Widget> _input() {
    return [
      const SizedBox(height: 8),
      const Text('여행 영상 링크를\n붙여넣어 주세요.', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.35)),
      const SizedBox(height: 8),
      const Text('영상 속 가게와 하고 싶었던 것을 찾아 드려요.', style: TextStyle(color: Brand.sub)),
      const SizedBox(height: 18),
      TextField(
        key: _fieldKey,
        controller: _link,
        decoration: InputDecoration(
          hintText: '링크 붙여넣기',
          prefixIcon: const Icon(Icons.link_rounded),
          suffixIcon: IconButton(
            tooltip: '붙여넣기',
            icon: const Icon(Icons.content_paste_rounded),
            onPressed: () async {
              final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
              if (t != null && t.trim().isNotEmpty) _link.text = t.trim();
            },
          ),
        ),
        onSubmitted: (_) => _analyze(),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 52,
        child: FilledButton(key: _findKey, onPressed: _analyze, child: const Text('가게 찾기')),
      ),
      const SizedBox(height: 10),
      const Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _Source(icon: Icons.smart_display_rounded, label: '유튜브 쇼츠·영상'),
          _Source(icon: Icons.camera_alt_rounded, label: '인스타 릴스'),
        ],
      ),
      const SizedBox(height: 24),
      // 링크 얻는 법: 줄글 대신 세 단계로
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(16)),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('링크는 이렇게 가져와요', style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 12),
            _HowStep(n: 1, text: '유튜브·인스타에서 영상의 공유 버튼'),
            _HowStep(n: 2, text: '링크 복사'),
            _HowStep(n: 3, text: '여기에 붙여넣고 가게 찾기', last: true),
          ],
        ),
      ),
      const SizedBox(height: 24),
      const Text('링크가 없다면 예시로 해 보세요.', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      for (final s in samples)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Brand.line),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                _link.text = s.url;
                _go('press');
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.play_circle_fill_rounded, color: Brand.main, size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(s.sub, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                        ],
                      ),
                    ),
                    const Text('넣기', style: TextStyle(color: Brand.main, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
  }


  Widget _loading() {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 48, height: 48, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(height: 20),
          Text('영상을 보고 가게를 찾고 있어요.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('화면 자막까지 읽어서 쇼츠는 20초쯤 걸려요.\n다른 앱으로 가도 괜찮아요.',
              textAlign: TextAlign.center, style: TextStyle(color: Brand.sub, height: 1.5)),
        ],
      ),
    );
  }

  List<Widget> _list() {
    final all = _chosen.length == _candidates.length;
    return [
      Row(
        children: [
          const Expanded(
            child: Text('여행 지도에 담을 곳을 골라 주세요.', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          TextButton(onPressed: _toggleAll, child: Text(all ? '모두 해제' : '모두 선택')),
        ],
      ),
      if (_started.elapsed.inSeconds > 0)
        Text('${_started.elapsed.inSeconds}초 만에 찾았어요.', style: const TextStyle(color: Brand.sub, fontSize: 12)),
      const SizedBox(height: 8),
      for (final c in _candidates)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: CandidateTile(
            key: c == _candidates.first ? _firstKey : null,
            candidate: c,
            selected: _chosen.contains(c.cid),
            onChanged: (v) => setState(() => v ? _chosen.add(c.cid) : _chosen.remove(c.cid)),
          ),
        ),
    ];
  }
}

class _Source extends StatelessWidget {
  const _Source({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: Brand.soft, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Brand.main),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Brand.main, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _HowStep extends StatelessWidget {
  const _HowStep({required this.n, required this.text, this.last = false});

  final int n;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Brand.main, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
