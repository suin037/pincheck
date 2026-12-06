import 'dart:math';

import 'package:flutter/material.dart';

import 'api.dart';
import 'models.dart';
import 'theme.dart';
import 'track.dart';

// 새 여행 지도 만들기. 탑승권을 채우듯 여행지, 이름, 날짜를 받음
class CreatePage extends StatefulWidget {
  const CreatePage({super.key, required this.api});

  final Api api;

  @override
  State<CreatePage> createState() => _CreatePageState();
}

class _CreatePageState extends State<CreatePage> {
  final _city = TextEditingController();
  final _name = TextEditingController();
  DateTime? _depart;
  DateTime? _return;
  // 비워 두면 출발 하루 전. 일주일 전처럼 바꿀 수 있음
  DateTime? _checkOn;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _city.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool depart) async {
    final now = DateTime.now();
    final first = depart ? DateTime(now.year, now.month, now.day) : (_depart ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: (depart ? _depart : _return) ?? first,
      firstDate: first,
      lastDate: DateTime(now.year + 2),
      helpText: depart ? '출발일' : '돌아오는 날',
    );
    if (picked == null) return;
    setState(() {
      if (depart) {
        _depart = picked;
        if (_return != null && _return!.isBefore(picked)) _return = null;
        if (_checkOn != null && !_checkOn!.isBefore(picked)) _checkOn = null;
      } else {
        _return = picked;
      }
    });
  }

  Future<void> _pickCheckIn() async {
    final depart = _depart;
    if (depart == null) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = depart.subtract(const Duration(days: 1)).isBefore(today) ? today : depart.subtract(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _checkOn ?? last,
      firstDate: today,
      lastDate: last,
      helpText: '핀체크인할 날',
    );
    if (picked == null) return;
    // 하루 전을 고르면 기본값과 같아서 비워 둠
    setState(() => _checkOn = isoDate(picked) == isoDate(depart.subtract(const Duration(days: 1))) ? null : picked);
  }

  Future<void> _create() async {
    final city = _city.text.trim();
    final name = _name.text.trim().isEmpty ? '$city 여행' : _name.text.trim();
    if (city.isEmpty || _depart == null) {
      setState(() => _error = '여행지와 출발일을 넣어 주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    Track.log('create_submit', screen: 'create', value: _return == null ? 'no_return' : 'with_return');
    try {
      final m = await widget.api.createMap(
        name: name,
        city: city,
        departOn: isoDate(_depart!),
        returnOn: _return == null ? null : isoDate(_return!),
        checkOn: _checkOn == null ? null : isoDate(_checkOn!),
      );
      if (mounted) Navigator.pop(context, TripMap.fromJson(m));
    } catch (e) {
      setState(() {
        _error = '지도를 만들지 못했어요: $e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkIn = _checkOn ?? _depart?.subtract(const Duration(days: 1));
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                const Text('어디로 떠나세요?', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text('탑승권을 채우면 여행 지도가 만들어져요.', style: TextStyle(color: Brand.sub)),
                const SizedBox(height: 20),
                _ticket(checkIn),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(14)),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: Brand.main),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '핀체크인이 뭐예요?\n', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.ink)),
                            TextSpan(
                              text: '비행기 타기 전날 체크인하듯, 출발 전에 저장한 곳이 아직 그대로인지 한 번에 확인하는 날이에요. '
                                  '메뉴가 끝났거나 문을 닫은 곳을 미리 확인해 드려요.',
                            ),
                          ]),
                          style: TextStyle(color: Color(0xFF4A5068), fontSize: 13, height: 1.55),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828))),
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            max(20, (MediaQuery.of(context).size.width - 480) / 2),
            8,
            max(20, (MediaQuery.of(context).size.width - 480) / 2),
            12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('친구 초대는 지도를 만든 뒤에 할 수 있어요.', style: TextStyle(color: Brand.sub, fontSize: 12)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _create,
                  child: const Text('탑승하기 · 여행 지도 만들기'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ticket(DateTime? checkIn) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Brand.line),
        boxShadow: const [BoxShadow(color: Color(0x1A1A1F36), blurRadius: 30, offset: Offset(0, 10))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: Brand.main,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: const Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('BOARDING PASS', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2)),
                      Text('PinCheck 여행 지도',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Icon(Icons.flight_rounded, color: Colors.white),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FROM', style: TextStyle(color: Brand.sub, fontSize: 11)),
                          Text('서울', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Icon(Icons.arrow_forward_rounded, color: Brand.main),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('TO', style: TextStyle(color: Brand.sub, fontSize: 11)),
                          TextField(
                            controller: _city,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Brand.main),
                            decoration: const InputDecoration(
                              hintText: '도쿄',
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _field(
                  '여행 지도 이름',
                  TextField(
                    controller: _name,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      hintText: _city.text.trim().isEmpty ? '일본 여행 let\'s go' : '${_city.text.trim()} 여행',
                      filled: false,
                      isDense: true,
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.only(top: 4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _dateField('출발일', _depart, () => _pick(true))),
                    const SizedBox(width: 14),
                    Expanded(child: _dateField('돌아오는 날 · 선택', _return, _depart == null ? null : () => _pick(false))),
                  ],
                ),
              ],
            ),
          ),
          _perforation(),
          InkWell(
            onTap: _depart == null ? null : _pickCheckIn,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('PIN CHECK-IN',
                            style: TextStyle(color: Brand.main, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1)),
                        const SizedBox(height: 2),
                        Text(
                          checkIn == null
                              ? '출발일을 고르면 정해져요.'
                              : '${koreanDate(checkIn)} · ${checkInLabelFor(_depart, checkIn)}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        if (checkIn != null)
                          const Text('눌러서 날짜를 바꿀 수 있어요.', style: TextStyle(color: Brand.sub, fontSize: 12)),
                      ],
                    ),
                  ),
                  const _Barcode(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Brand.line, width: 1.5))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Brand.sub, fontSize: 11)),
          child,
        ],
      ),
    );
  }

  Widget _dateField(String label, DateTime? value, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      child: _field(
        label,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            value == null ? '날짜 고르기' : koreanDate(value),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: value == null ? const Color(0xFF9AA0B4) : Brand.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _perforation() {
    return SizedBox(
      height: 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 18,
            right: 18,
            top: 11,
            child: LayoutBuilder(
              builder: (_, box) => Row(
                children: List.generate(
                  (box.maxWidth / 8).floor(),
                  (_) => Container(width: 4, height: 2, margin: const EdgeInsets.only(right: 4), color: Brand.line),
                ),
              ),
            ),
          ),
          for (final left in [true, false])
            Positioned(
              left: left ? -12 : null,
              right: left ? null : -12,
              top: 0,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Brand.line),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Barcode extends StatelessWidget {
  const _Barcode();

  @override
  Widget build(BuildContext context) {
    const widths = [2.0, 1.0, 3.0, 1.0, 2.0, 1.0, 1.0, 3.0, 2.0, 1.0, 2.0, 3.0, 1.0, 1.0, 2.0];
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          for (final w in widths) Container(width: w, margin: const EdgeInsets.only(right: 2), color: Brand.ink),
        ],
      ),
    );
  }
}
