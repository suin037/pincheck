import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'theme.dart';
import 'track.dart';

// 처음 들어온 사람에게 한 번만, 실제 화면 캡처로 처음부터 끝까지의 흐름을 보여 줌
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

// spot: 캡처 안에서 비출 곳 (왼쪽, 위, 너비, 높이를 0~1 비율로)
const _steps = [
  (
    image: 'assets/onboarding/ob0.png',
    spot: Rect.fromLTWH(0.057, 0.189, 0.884, 0.413),
    step: '여행 지도 만들기',
    title: '어디로 떠나는지\n알려 주세요.',
    body: '도시와 출발일을 넣으면 여행 지도가 만들어져요.',
    tip: '도시와 출발일만 넣으면 돼요.',
  ),
  (
    image: 'assets/onboarding/ob1.png',
    spot: Rect.fromLTWH(0.05, 0.80, 0.90, 0.056),
    step: '링크 복사',
    title: '가고 싶은 곳이 나온\n영상 링크를 복사해요.',
    body: '유튜브·인스타에서 공유 → 링크 복사를 눌러요.',
    tip: '여기를 눌러 링크를 복사해요.',
  ),
  (
    image: 'assets/onboarding/ob2.png',
    spot: Rect.fromLTWH(0.045, 0.241, 0.91, 0.138),
    step: '붙여넣기',
    title: 'PinCheck에 붙여넣고\n가게 찾기를 눌러요.',
    body: '지도 화면의 + 버튼을 누르면 링크를 넣는 칸이 나와요.',
    tip: '복사한 링크를 붙여넣어요.',
  ),
  (
    image: 'assets/onboarding/ob3.png',
    spot: Rect.fromLTWH(0.045, 0.171, 0.91, 0.162),
    step: '골라 담기',
    title: '영상 속 가게와\n하고 싶었던 것을 찾아 줘요.',
    body: '왜 가고 싶었는지와 그 장면까지 같이 담겨요.',
    tip: '가게 · 할 일 · 영상 속 한마디',
  ),
  (
    image: 'assets/onboarding/ob4.png',
    spot: Rect.fromLTWH(0.055, 0.082, 0.89, 0.262),
    step: '친구와 같이',
    title: '친구가 담으면\n지도 위에 바로 떠요.',
    body: '초대 링크 하나로 같은 지도를 써요. 누가 어떤 이유로 담았는지 한눈에 보여요.',
    tip: '지원님이 담은 곳과 그 이유',
  ),
  (
    image: 'assets/onboarding/ob7.png',
    spot: Rect.fromLTWH(0.057, 0.483, 0.887, 0.175),
    step: '장면·지도 바로가기',
    title: '그 장면도, 길 찾기도\n한 번에 열어요.',
    body: '담은 곳을 누르면 영상 속 그 장면부터 다시 보고, 구글 지도로 바로 갈 수 있어요.',
    tip: '영상 그 장면부터 보기 · 구글 지도로 열기',
  ),
  (
    image: 'assets/onboarding/ob5.png',
    spot: Rect.fromLTWH(0.045, 0.35, 0.91, 0.088),
    step: '핀체크인',
    title: '출발 전날,\n핀체크인으로 확인해요.',
    body: '비행기 체크인처럼 떠나기 전에 담은 곳의 영업과 메뉴를 한 번에 확인해요. 문을 닫았거나 바뀐 곳은 빨간 도장으로 알려 드려요.',
    tip: '폐업한 곳은 빨간 도장이 찍혀요.',
  ),
];

// 캡처 이미지 비율 (가로/세로). 휴대폰 캡처 기준
const _ratio = 1080 / 2640;

class _OnboardingState extends State<Onboarding> with SingleTickerProviderStateMixin {
  int _i = 0;
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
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

  @override
  Widget build(BuildContext context) {
    final s = _steps[_i];
    // 앱에서는 공유 → PinCheck로 바로 담을 수 있다는 것만 한 줄 더
    final body = (_i == 1 && !kIsWeb) ? '${s.body}\n앱에서는 공유 → PinCheck를 누르면 바로 담겨요.' : s.body;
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.35)),
                      const SizedBox(height: 6),
                      Text(body, style: const TextStyle(color: Brand.sub, height: 1.5)),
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
                          child: _Shot(key: ValueKey(_i), image: s.image, spot: s.spot, tip: s.tip, pulse: _pulse),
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
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Brand.line, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x1A1A1F36), blurRadius: 24, offset: Offset(0, 8))],
        ),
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
                    errorBuilder: (_, __, ___) => Container(color: Brand.fill),
                  ),
                ),
                // 비출 곳 밖은 살짝만 흐리게
                Positioned.fill(child: CustomPaint(painter: _Dim(r))),
                // 비춘 곳 테두리가 은은하게 깜빡임
                Positioned.fromRect(
                  rect: r.inflate(4),
                  child: AnimatedBuilder(
                    animation: pulse,
                    builder: (_, __) => DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Brand.main.withValues(alpha: 0.5 + 0.5 * pulse.value), width: 2.5),
                        boxShadow: [BoxShadow(color: Brand.main.withValues(alpha: 0.3 * pulse.value), blurRadius: 14)],
                      ),
                    ),
                  ),
                ),
                // 화살표 달린 파란 말풍선
                Positioned(
                  left: 10,
                  right: 10,
                  top: below ? r.bottom + 10 : null,
                  bottom: below ? null : box.maxHeight - r.top + 10,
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
          }),
        ),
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
    canvas.drawPath(Path.combine(PathOperation.difference, all, cut), Paint()..color = const Color(0x381A1F36));
  }

  @override
  bool shouldRepaint(_Dim old) => old.hole != hole;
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
