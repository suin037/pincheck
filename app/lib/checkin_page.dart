import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'models.dart';
import 'stamp.dart';
import 'theme.dart';
import 'track.dart';

// 핀체크인 중 화면. 서버는 결과를 한 번에 돌려줘서, 기다리는 동안 진행을 보여 주고
// 결과가 오면 가게마다 도장을 하나씩 찍음
class CheckInPage extends StatefulWidget {
  const CheckInPage({super.key, required this.api, required this.trip, required this.pins});

  final Api api;
  final TripMap trip;
  final List<Pin> pins;

  @override
  State<CheckInPage> createState() => _CheckInPageState();
}

class _CheckInPageState extends State<CheckInPage> {
  final Map<String, Verdict> _done = {};
  double _progress = 0;
  String? _error;
  bool _finished = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _error = null;
      _progress = 0;
    });
    // 한 곳에 몇 초씩 걸려서 대략 그만큼 진행 막대를 채우다가 90%에서 기다림
    final expected = (widget.pins.length / 4).ceil() * 6 + 4;
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted) return;
      setState(() => _progress = (_progress + 0.2 / expected).clamp(0, 0.9).toDouble());
    });
    try {
      final results = await widget.api.runCheck(widget.trip.id);
      _timer?.cancel();
      for (final r in results) {
        final m = Map<String, dynamic>.from(r);
        await Future.delayed(const Duration(milliseconds: 280));
        if (!mounted) return;
        setState(() {
          _done[m['pin_id'].toString()] = verdictOf(m['status'] as String?);
          _progress = 0.9 + 0.1 * _done.length / results.length;
        });
      }
      setState(() => _finished = true);
      Track.log('checkin_done', screen: 'checkin', mapId: widget.trip.id,
          value: 'ok${_count(Verdict.ok)}/issue${_count(Verdict.issue)}/unknown${_count(Verdict.unknown)}');
    } catch (e) {
      _timer?.cancel();
      Track.log('checkin_error', screen: 'checkin', mapId: widget.trip.id);
      if (mounted) setState(() => _error = '핀체크인하지 못했어요. 서버가 켜져 있는지 확인해 주세요.\n$e');
    }
  }

  int _count(Verdict v) => _done.values.where((x) => x == v).length;

  @override
  Widget build(BuildContext context) {
    final total = widget.pins.length;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('핀체크인 · ${widget.trip.name}', style: const TextStyle(color: Brand.sub)),
                  const SizedBox(height: 4),
                  Text(
                    _finished ? '핀체크인을 마쳤어요.' : '저장한 이유가\n아직 가능한지 보고 있어요.',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  if (_finished)
                    Row(
                      children: [
                        BigStamp(date: DateTime.now(), width: 110),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '갈 수 있어요 ${_count(Verdict.ok)}곳\n'
                            '확인 필요 ${_count(Verdict.issue)}곳\n'
                            '아직 몰라요 ${_count(Verdict.unknown)}곳',
                            style: const TextStyle(fontSize: 15, height: 1.6, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    Row(
                      children: [
                        Text('${_done.length} / $total곳',
                            style: const TextStyle(color: Brand.main, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (_error == null)
                          const Text('가게마다 홈페이지와 지도를 보고 있어요.', style: TextStyle(color: Brand.sub, fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: _progress, minHeight: 8, color: Brand.button),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Color(0xFFC62828))),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _run, child: const Text('다시 하기')),
                  ],
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.separated(
                      itemCount: widget.pins.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final p = widget.pins[i];
                        final v = _done[p.id];
                        return Opacity(
                          opacity: v == null ? 0.55 : 1,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                      Text(p.headline,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Brand.sub, fontSize: 12)),
                                    ],
                                  ),
                                ),
                                SizedBox(
                                  width: 96,
                                  height: 40,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: v == null
                                        ? Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Brand.line, width: 2),
                                            ),
                                          )
                                        : SmallStamp(verdict: v, height: 38),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_finished)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('결과 보기')),
                    )
                  else
                    const Center(
                      child: Text('1분 안에 끝나요.', style: TextStyle(color: Brand.sub, fontSize: 13)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
