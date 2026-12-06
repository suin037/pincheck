import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'theme.dart';
import 'track.dart';

// 처음 들어온 사람에게 한 번만, 실제 화면 캡처 위에 눌러야 할 곳을 비춰 보여 줌
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

// spot: 캡처 안에서 비출 곳 (왼쪽, 위, 너비, 높이를 0~1 비율로)
const _steps = [
  (
    image: 'assets/onboarding/ob1.png',
    spot: Rect.fromLTWH(0.05, 0.80, 0.90, 0.056),
    tip: '공유 → 링크 복사',
    title: '유튜브·인스타에서\n여행 영상 링크를 복사해요.',
  ),
  (
    image: 'assets/onboarding/ob2.png',
    spot: Rect.fromLTWH(0.045, 0.241, 0.91, 0.138),
    tip: '붙여넣고 가게 찾기',
    title: 'PinCheck에 붙여넣으면\n영상 속 가게를 찾아 줘요.',
  ),
  (
    image: 'assets/onboarding/ob3.png',
    spot: Rect.fromLTWH(0.045, 0.171, 0.91, 0.162),
    tip: '가게 · 하고 싶은 것 · 그 장면',
    title: '왜 가고 싶었는지까지\n같이 담겨요.',
  ),
  (
    image: 'assets/onboarding/ob4.png',
    spot: Rect.fromLTWH(0.055, 0.082, 0.89, 0.262),
    tip: '친구가 담은 곳과 이유',
    title: '친구와 같은 지도에\n같이 쌓아요.',
  ),
  (
    image: 'assets/onboarding/ob5.png',
    spot: Rect.fromLTWH(0.045, 0.35, 0.91, 0.088),
    tip: '문 닫은 곳은 빨간 도장',
    title: '출발 전 핀체크인으로\n아직 그대로인지 확인해요.',
  ),
];

// 안드로이드 앱에서는 첫 장을 "공유 → PinCheck"로 보여 줌
const _appFirst = (
  image: 'assets/onboarding/ob1_app.png',
  spot: Rect.fromLTWH(0.295, 0.805, 0.14, 0.09),
  tip: '공유 → PinCheck',
  title: '유튜브·인스타에서\n공유 → PinCheck를 눌러요.',
);

// 캡처 이미지 비율 (가로/세로). 휴대폰 캡처 기준
const _ratio = 1080 / 2640;

class _OnboardingState extends State<Onboarding> with SingleTickerProviderStateMixin {
  int _i = 0;
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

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
    if (_i > 0) setState(() => _i--);
  }

  @override
  Widget build(BuildContext context) {
    final s = (_i == 0 && !kIsWeb) ? _appFirst : _steps[_i];
    return Scaffold(
      backgroundColor: Brand.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  Text('${_i + 1} / ${_steps.length}', style: const TextStyle(color: Colors.white70)),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      Track.log('onboard_skip', screen: 'onboarding', value: _i + 1);
                      widget.onDone();
                    },
                    child: const Text('건너뛰기', style: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: _next,
                onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0) > 0 ? _back() : _next(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _Shot(key: ValueKey(_i), image: s.image, spot: s.spot, tip: s.tip, pulse: _pulse),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Text(
                    s.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, height: 1.4),
                  ),
                  const SizedBox(height: 16),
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
                            color: k == _i ? Colors.white : Colors.white24,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.ink),
                      onPressed: _next,
                      child: Text(_i == _steps.length - 1 ? '시작하기' : '다음'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shot extends StatelessWidget {
  const _Shot({super.key, required this.image, required this.spot, required this.tip, required this.pulse});

  final String image;
  final Rect spot;
  final String tip;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: _ratio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: LayoutBuilder(builder: (context, box) {
          final r = Rect.fromLTWH(
            spot.left * box.maxWidth,
            spot.top * box.maxHeight,
            spot.width * box.maxWidth,
            spot.height * box.maxHeight,
          );
          final below = r.center.dy < box.maxHeight * 0.55;
          return Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  image,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, __, ___) => Container(color: Colors.white),
                ),
              ),
              // 비출 곳만 남기고 어둡게
              Positioned.fill(child: CustomPaint(painter: _Dim(r))),
              // 누르는 위치를 알려 주는 퍼지는 원
              Positioned(
                left: r.center.dx - 28,
                top: r.center.dy - 28,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: pulse,
                    builder: (_, __) => Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Brand.main.withValues(alpha: 1 - pulse.value),
                          width: 2 + 6 * (1 - pulse.value),
                        ),
                      ),
                      transform: Matrix4.identity()
                        ..translate(28.0, 28.0)
                        ..scale(0.6 + 0.6 * pulse.value)
                        ..translate(-28.0, -28.0),
                    ),
                  ),
                ),
              ),
              // 설명 말풍선
              Positioned(
                left: 12,
                right: 12,
                top: below ? r.bottom + 10 : null,
                bottom: below ? null : box.maxHeight - r.top + 10,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)],
                    ),
                    child: Text(tip, style: const TextStyle(color: Brand.main, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _Dim extends CustomPainter {
  _Dim(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final cut = Path()..addRRect(RRect.fromRectAndRadius(hole.inflate(4), const Radius.circular(12)));
    canvas.drawPath(Path.combine(PathOperation.difference, all, cut), Paint()..color = Colors.black.withValues(alpha: 0.55));
    canvas.drawRRect(
      RRect.fromRectAndRadius(hole.inflate(4), const Radius.circular(12)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Dim old) => old.hole != hole;
}
