import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'candidate_tile.dart';
import 'models.dart';
import 'pin_map.dart';
import 'status_badge.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _api = Api();
  final _link = TextEditingController();

  String? _mapId;
  bool _useVideo = true;
  bool _busy = false;
  String? _message;
  String? _error;

  String? _jobId;
  List<Candidate> _candidates = [];
  final Set<int> _chosen = {};
  List<Pin> _pins = [];
  int _tab = 0;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadMap();
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  // 지도 id를 기기에 기억해 두고, 없거나 서버에서 사라졌으면 새로 만듦
  Future<void> _loadMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString('map_id');
      if (id == null || await _api.getMap(id) == null) {
        id = (await _api.createMap())['id'].toString();
        await prefs.setString('map_id', id);
      }
      _mapId = id;
      await _loadPins();
    } catch (e) {
      setState(() => _error = '서버에 연결하지 못했어요 ($apiUrl)\n$e');
    }
  }

  Future<void> _loadPins() async {
    final data = await _api.listPins(_mapId!);
    setState(() => _pins = [for (final p in data) Pin.fromJson(Map<String, dynamic>.from(p))]);
  }

  Future<void> _analyze() async {
    final url = _link.text.trim();
    if (url.isEmpty || _mapId == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _candidates = [];
      _chosen.clear();
      _message = '영상을 보고 가게를 찾는 중이에요. 쇼츠는 20초 정도 걸려요.';
    });

    try {
      final job = await _api.analyze(_mapId!, url, _useVideo);
      _jobId = job['id'].toString();
      final result = await _waitJob(_jobId!);
      if (result['status'] == 'error') {
        throw ApiError('분석하지 못했어요: ${result['error']}');
      }
      final list = [
        for (final c in result['candidates'] as List) Candidate.fromJson(Map<String, dynamic>.from(c)),
      ];
      setState(() {
        _candidates = list;
        _chosen.addAll(list.where((c) => c.defaultSelected).map((c) => c.cid));
        _message = list.isEmpty ? '영상에서 가게를 찾지 못했어요.' : null;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _message = null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // 분석은 서버 뒤에서 돌아가서 끝날 때까지 2초마다 확인
  Future<Map<String, dynamic>> _waitJob(String jobId) async {
    for (var i = 0; i < 150; i++) {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) break;
      final job = await _api.getJob(jobId);
      if (job['status'] != 'pending') return job;
    }
    throw ApiError('분석이 너무 오래 걸려요. 잠시 뒤 다시 해 주세요.');
  }

  Future<void> _save() async {
    if (_jobId == null || _chosen.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _api.savePins(_mapId!, _jobId!, _chosen.toList());
      final n = _chosen.length;
      setState(() {
        _candidates = [];
        _chosen.clear();
        _link.clear();
        _message = '$n곳을 지도에 저장했어요.';
        _tab = 1;
      });
      await _loadPins();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // 저장한 곳마다 지금도 갈 수 있는지 서버에서 확인하고 결과를 다시 불러옴
  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      await _api.runCheck(_mapId!);
      await _loadPins();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('확인하지 못했어요: $e')));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PinCheck')),
      body: _tab == 0 ? _findView(context) : _mapView(context),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.search), label: '찾기'),
          NavigationDestination(icon: const Icon(Icons.map_outlined), label: '지도 ${_pins.length}'),
        ],
      ),
    );
  }

  Widget _findView(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _link,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: '여행 영상 링크',
                hintText: '유튜브 쇼츠나 인스타 릴스 링크를 붙여넣어 주세요',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _analyze(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('화면 자막까지 읽기'),
              subtitle: const Text('유튜브 영상만 해당돼요'),
              value: _useVideo,
              onChanged: _busy ? null : (v) => setState(() => _useVideo = v),
            ),
            FilledButton(
              onPressed: _busy || _mapId == null ? null : _analyze,
              child: const Text('가게 찾기'),
            ),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!)),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_candidates.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('찾은 곳 ${_candidates.length}곳', style: text.titleMedium),
              const Text('저장할 곳을 골라 주세요'),
              for (final c in _candidates)
                CandidateTile(
                  candidate: c,
                  selected: _chosen.contains(c.cid),
                  onChanged: (v) => setState(() => v ? _chosen.add(c.cid) : _chosen.remove(c.cid)),
                ),
              FilledButton(
                onPressed: _busy || _chosen.isEmpty ? null : _save,
                child: Text('지도에 저장 (${_chosen.length}곳)'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _mapView(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;

    return Column(
      children: [
        Expanded(flex: 3, child: PinMap(pins: _pins)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(child: Text('저장한 곳 ${_pins.length}곳')),
              FilledButton.icon(
                onPressed: _checking || _pins.isEmpty || _mapId == null ? null : _check,
                icon: _checking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.fact_check_outlined),
                label: const Text('출발 전 확인'),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: _pins.isEmpty
              ? const Center(child: Text('아직 저장한 곳이 없어요'))
              : ListView(
                  children: [
                    for (final p in _pins)
                      ListTile(
                        title: Row(
                          children: [
                            Expanded(child: Text(p.name)),
                            StatusBadge(status: p.checkStatus),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final r in p.reasons) Text('· $r'),
                            if (p.address != null) Text(p.address!, style: small),
                            if (p.checkStatus != null && p.checkNote != null)
                              Text(p.checkNote!, style: small?.copyWith(color: statusColors[p.checkStatus])),
                          ],
                        ),
                        trailing: p.checkSource == null
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.open_in_new),
                                tooltip: '구글 지도에서 보기',
                                onPressed: () => launchUrl(Uri.parse(p.checkSource!)),
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
