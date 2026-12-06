import 'package:flutter/material.dart';

import 'api.dart';
import 'candidate_tile.dart';
import 'models.dart';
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
  });

  final Api api;
  final String mapId;
  // 담을 지도를 바꿀 수 있게 내 여행 지도 목록을 받음. 기본은 지금 보는 지도
  final List<TripMap> trips;
  final String? url;
  final String? by;
  final String? byId;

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

  @override
  void initState() {
    super.initState();
    if (widget.url != null) {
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
    Track.log('analyze', screen: 'find', mapId: widget.mapId, value: url.contains('instagram') ? 'instagram' : 'youtube');
    try {
      final job = await widget.api.analyze(widget.mapId, url, true);
      _jobId = job['id'].toString();
      final result = await _waitJob(_jobId!);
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
    setState(() => _busy = true);
    try {
      await widget.api.savePins(_target, _jobId!, _chosen.toList(), by: widget.by, byId: widget.byId);
      Track.log('save_choice', screen: 'find', mapId: _target, value: '${_chosen.length}/${_candidates.length}');
      if (mounted) Navigator.pop(context, (_chosen.length, _target));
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
    return Scaffold(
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
                : ListView(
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
            const Text('에 담아요', style: TextStyle(color: Brand.sub)),
            const Icon(Icons.expand_more_rounded, color: Brand.sub, size: 20),
          ],
        ),
      ),
    );
  }

  List<Widget> _input() {
    return [
      const Text('유튜브 쇼츠나 인스타 릴스 링크를 붙여넣어 주세요',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      const Text('영상을 보고 가게와 가고 싶은 이유를 찾아 드려요. 다음부터는 앱에서 공유하면 바로 담겨요.',
          style: TextStyle(color: Brand.sub, height: 1.5)),
      const SizedBox(height: 12),
      TextField(
        controller: _link,
        decoration: const InputDecoration(hintText: 'https://youtube.com/shorts/...'),
        onSubmitted: (_) => _analyze(),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: _analyze, child: const Text('가게 찾기')),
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
          Text('영상을 보고 가게를 찾고 있어요', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('화면 자막까지 읽어서 쇼츠는 20초쯤 걸려요\n다른 앱으로 가도 괜찮아요',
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
            child: Text('여행 지도에 담을 곳을 골라 주세요', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          TextButton(onPressed: _toggleAll, child: Text(all ? '모두 해제' : '모두 선택')),
        ],
      ),
      if (_started.elapsed.inSeconds > 0)
        Text('${_started.elapsed.inSeconds}초 만에 찾았어요', style: const TextStyle(color: Brand.sub, fontSize: 12)),
      const SizedBox(height: 8),
      for (final c in _candidates)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: CandidateTile(
            candidate: c,
            selected: _chosen.contains(c.cid),
            onChanged: (v) => setState(() => v ? _chosen.add(c.cid) : _chosen.remove(c.cid)),
          ),
        ),
    ];
  }
}
