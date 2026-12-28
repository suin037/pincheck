import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'theme.dart';
import 'track.dart';

// 처음 들어온 사람에게 한 번만, 핵심 기능 세 가지를 실제 화면 캡처로 보여 줌
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

// spot: 캡처 안에서 비출 곳 (왼쪽, 위, 너비, 높이를 0~1 비율로), radius: 캡처(가로 720) 기준 모서리 둥글기
const _steps = [
  (
    image: 'assets/onboarding/ob3.png',
    spot: Rect.fromLTWH(0.0458, 0.1494, 0.9083, 0.175),
    radius: 22.0,
    step: '링크로 담기',
    title: '링크 공유 한 번으로\n장소와 가고 싶었던 이유를 담기',
    body: '유튜브·인스타 링크를 붙여넣으면 영상 속 가게와 가고 싶었던 이유, 그 장면까지 찾아 줘요.',
    tip: '가게 · 할 일 · 영상 속 한마디',
  ),
  (
    image: 'assets/onboarding/ob4.png',
    spot: Rect.fromLTWH(0.0556, 0.0488, 0.8875, 0.2881),
    radius: 30.0,
    step: '친구와 같이',
    title: '같이 갈 친구와\n한 지도에 같이 담기',
    body: '초대 링크 하나로 같은 지도를 써요. 누가 어떤 이유로 담았는지 한눈에 보여요.',
    tip: '친구가 담은 곳과 그 이유',
  ),
  (
    image: 'assets/onboarding/ob5.png',
    spot: Rect.fromLTWH(0.05, 0.3425, 0.9, 0.0994),
    radius: 12.0,
    step: '핀체크인',
    title: '출발 전날,\n핀체크인으로 확인하세요!',
    body: '비행기 체크인처럼 떠나기 전에 담은 곳의 영업과 메뉴를 한 번에 확인해요. 문을 닫았거나 바뀐 곳은 빨간 도장으로 알려 드려요.',
    tip: '폐업한 곳은 빨간 도장이 찍혀요.',
  ),
];

// 캡처 이미지 비율 (가로/세로). 상태 표시줄과 하단 버튼 줄을 잘라 낸 720 x 1600 기준
const _ratio = 720 / 1600;

class _OnboardingState extends State<Onboarding> with SingleTickerProviderStateMixin {
  int _i = 0;
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
    ..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    Track.log('onboard_view', screen: 'onboarding', value: 1);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _next() {
    if (_i == _steps.length - 1) {
      Track.log('onboard_done', screen: 'onboarding');
      widget.onDone();
      return;
    }
    setState(() => _i++);
    Track.log('onboard_view', screen: 'onboarding', value: _i + 1);
  }

  void _back() {
    if (_i == 0) return;
    setState(() => _i--);
    Track.log('onboard_back', screen: 'onboarding', value: _i + 1);
  }

  // 앱에서는 공유 → PinCheck로 바로 담을 수 있다는 것만 한 줄 더
  String _bodyOf(int k) =>
      (k == 0 && !kIsWeb) ? '${_steps[k].body}\n앱에서는 공유 → PinCheck를 누르면 바로 담겨요.' : _steps[k].body;

  @override
  Widget build(BuildContext context) {
    final s = _steps[_i];
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 8, 0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Brand.soft, borderRadius: BorderRadius.circular(20)),
                        child: Text('${_i + 1}/${_steps.length} · ${s.step}',
                            style: const TextStyle(color: Brand.main, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          Track.log('onboard_skip', screen: 'onboarding', value: _i + 1);
                          widget.onDone();
                        },
                        child: const Text('건너뛰기', style: TextStyle(color: Brand.sub)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                  // 장마다 글 길이가 달라도 사진 크기가 같도록 가장 긴 글 높이로 자리를 잡음
                  child: Stack(
                    children: [
                      for (var k = 0; k < _steps.length; k++)
                        Visibility(
                          visible: k == _i,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: _Text(title: _steps[k].title, body: _bodyOf(k)),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: _next,
                    onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0) > 0 ? _back() : _next(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: _Shot(key: ValueKey(_i), image: s.image, spot: s.spot, radius: s.radius, tip: s.tip, pulse: _pulse),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var k = 0; k < _steps.length; k++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: k == _i ? 18 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: k == _i ? Brand.main : Brand.line,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          // 첫 장에서는 이전 버튼 없이 다음만
                          if (_i > 0) ...[
                            SizedBox(
                              width: 96,
                              height: 52,
                              child: OutlinedButton(onPressed: _back, child: const Text('이전')),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _next,
                                child: Text(_i == _steps.length - 1 ? '시작하기' : '다음'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Text extends StatelessWidget {
  const _Text({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.35)),
        const SizedBox(height: 6),
        Text(body, style: const TextStyle(color: Brand.sub, height: 1.5)),
      ],
    );
  }
}

// 아이폰 17 모양 안에 캡처를 넣고, 비출 곳에 깜빡이는 테두리와 말풍선을 올림
class _Shot extends StatelessWidget {
  const _Shot({super.key, required this.image, required this.spot, required this.radius, required this.tip, required this.pulse});

  final String image;
  final Rect spot;
  final double radius;
  final String tip;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // 아이폰 17 비율을 화면 폭 w 기준으로: 테두리 0.028w, 상태 표시줄 0.134w, 홈 막대 자리 0.05w
      const side = 3.0;
      // 바깥 테두리 선 두께(1.2 x 2)만큼 빼고 계산
      final byHeight = (c.maxHeight - 2.4) / (1 / _ratio + 0.134 + 0.05 + 0.056);
      final w = math.max(0.0, math.min((c.maxWidth - side * 2 - 2.4) / 1.056, byHeight));
      final bezel = w * 0.028;
      final status = w * 0.134;
      final home = w * 0.05;
      final corner = w * 0.137;
      final phone = Container(
        width: w + bezel * 2 + 2.4,
        padding: EdgeInsets.all(bezel),
        decoration: BoxDecoration(
          color: const Color(0xFF0B0B0D),
          borderRadius: BorderRadius.circular(corner + bezel),
          // 바깥 알루미늄 테두리
          border: Border.all(color: const Color(0xFF8E8E93), width: 1.2),
          boxShadow: const [BoxShadow(color: Color(0x2E1A1F36), blurRadius: 26, offset: Offset(0, 12))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(corner),
          child: ColoredBox(
            color: Colors.white,
            child: Stack(
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: status, child: _StatusBar(w: w)),
                    SizedBox(width: w, height: w / _ratio, child: _screen(w, w / _ratio)),
                    SizedBox(height: home),
                  ],
                ),
                // 다이내믹 아일랜드
                Positioned(
                  top: w * 0.027,
                  left: w * 0.343,
                  child: Container(
                    width: w * 0.313,
                    height: w * 0.092,
                    decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(w * 0.05)),
                  ),
                ),
                // 홈 막대
                Positioned(
                  bottom: home * 0.3,
                  left: w * 0.33,
                  child: Container(
                    width: w * 0.34,
                    height: math.max(3.0, w * 0.0125),
                    decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      // 옆면 버튼: 왼쪽 동작 버튼과 음량 버튼, 오른쪽 측면 버튼
      Widget button(double top, double length, {required bool left}) => Positioned(
            top: top,
            left: left ? 0 : null,
            right: left ? null : 0,
            child: Container(
              width: side + 1,
              height: length,
              decoration: BoxDecoration(color: const Color(0xFF8E8E93), borderRadius: BorderRadius.circular(2)),
            ),
          );
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: phone),
          button(w * 0.36, w * 0.09, left: true),
          button(w * 0.52, w * 0.16, left: true),
          button(w * 0.72, w * 0.16, left: true),
          button(w * 0.58, w * 0.26, left: false),
        ],
      );
    });
  }

  Widget _screen(double width, double height) {
    final r = Rect.fromLTWH(spot.left * width, spot.top * height, spot.width * width, spot.height * height);
    final below = r.center.dy < height * 0.55;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Image.asset(
            image,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorBuilder: (_, __, ___) => Container(color: Brand.fill),
          ),
        ),
        // 카드 테두리에 딱 맞춰 깜빡임
        Positioned.fromRect(
          rect: r.inflate(1.5),
          child: AnimatedBuilder(
            animation: pulse,
            builder: (_, __) => DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius * width / 720 + 1.5),
                border: Border.all(color: Brand.main.withValues(alpha: 0.15 + 0.85 * pulse.value), width: 3),
              ),
            ),
          ),
        ),
        // 화살표 달린 파란 말풍선
        Positioned(
          left: 10,
          right: 10,
          top: below ? r.bottom + 10 : null,
          bottom: below ? null : height - r.top + 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (below) CustomPaint(size: const Size(14, 7), painter: _Arrow(up: true)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Brand.main,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [BoxShadow(color: Color(0x331A1F36), blurRadius: 10, offset: Offset(0, 3))],
                ),
                child: Text(tip,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              if (!below) CustomPaint(size: const Size(14, 7), painter: _Arrow(up: false)),
            ],
          ),
        ),
      ],
    );
  }
}

// 아이폰 상태 표시줄: 왼쪽 시간, 오른쪽 신호·와이파이·배터리
class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.w});

  final double w;

  @override
  Widget build(BuildContext context) {
    final size = w * 0.045;
    return Padding(
      padding: EdgeInsets.fromLTRB(w * 0.1, w * 0.035, w * 0.075, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('9:41', style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: Colors.black, height: 1.6)),
          const Spacer(),
          Padding(
            padding: EdgeInsets.only(top: size * 0.35),
            child: Row(
              children: [
                Icon(Icons.signal_cellular_alt_rounded, size: size * 1.1, color: Colors.black),
                SizedBox(width: size * 0.25),
                Icon(Icons.wifi_rounded, size: size * 1.1, color: Colors.black),
                SizedBox(width: size * 0.25),
                Icon(Icons.battery_full_rounded, size: size * 1.2, color: Colors.black),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends CustomPainter {
  _Arrow({required this.up});

  final bool up;

  @override
  void paint(Canvas canvas, Size s) {
    final p = up
        ? (Path()
          ..moveTo(0, s.height)
          ..lineTo(s.width / 2, 0)
          ..lineTo(s.width, s.height))
        : (Path()
          ..moveTo(0, 0)
          ..lineTo(s.width / 2, s.height)
          ..lineTo(s.width, 0));
    canvas.drawPath(p..close(), Paint()..color = Brand.main);
  }

  @override
  bool shouldRepaint(_Arrow old) => old.up != up;
}
