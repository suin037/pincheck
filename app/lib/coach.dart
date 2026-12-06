import 'package:flutter/material.dart';

import 'theme.dart';

// 화면을 가리지 않고, 눌러 볼 곳 테두리만 반짝이며 옆에 말풍선으로 "누르면 무엇이 되는지" 알려 줌
// 덮개는 터치를 모두 통과시켜서 사용자가 실제 화면을 그대로 누름
typedef CoachTip = (GlobalKey key, String text);

class Coach extends StatefulWidget {
  const Coach({super.key, required this.child, this.tips = const [], this.block = false, this.holes, this.onSkip});

  final Widget child;
  final List<CoachTip> tips;
  // block이면 안내하는 곳(holes, 없으면 말풍선 대상)만 누를 수 있고 나머지는 막음
  final bool block;
  final List<GlobalKey>? holes;
  final VoidCallback? onSkip;

  @override
  State<Coach> createState() => _CoachState();
}

class _CoachState extends State<Coach> with SingleTickerProviderStateMixin {
  List<Rect?> _rects = [];
  List<Rect?> _holes = [];
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Rect? _find(GlobalKey key) {
    final t = key.currentContext?.findRenderObject();
    final me = context.findRenderObject();
    if (t is RenderBox && me is RenderBox && t.attached && t.hasSize) {
      return t.localToGlobal(Offset.zero, ancestor: me) & t.size;
    }
    return null;
  }

  // 화면이 그려진 뒤 대상 위치를 재고, 바뀌었으면 다시 그림
  void _measure() {
    if (!mounted) return;
    final next = [for (final t in widget.tips) _find(t.$1)];
    bool near(Rect? a, Rect? b) =>
        (a == null || b == null) ? a == b : (a.topLeft - b.topLeft).distance < 0.5 && (a.width - b.width).abs() < 0.5 && (a.height - b.height).abs() < 0.5;
    bool sameList(List<Rect?> x, List<Rect?> y) =>
        x.length == y.length && [for (var i = 0; i < x.length; i++) near(x[i], y[i])].every((v) => v);
    final holes = [for (final k in widget.holes ?? [for (final t in widget.tips) t.$1]) _find(k)];
    if (!sameList(next, _rects) || !sameList(holes, _holes)) {
      setState(() {
        _rects = next;
        _holes = holes;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tips.isNotEmpty || _rects.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
    return LayoutBuilder(builder: (context, box) {
      final items = <Widget>[];
      for (var i = 0; i < widget.tips.length && i < _rects.length; i++) {
        final r = _rects[i];
        if (r != null) items.addAll(_tip(r, widget.tips[i].$2, box.biggest));
      }
      final blocking = widget.block && widget.tips.isNotEmpty;
      final holes = [for (final h in _holes) if (h != null) h];
      return Stack(
        children: [
          widget.child,
          // 안내 중에는 정한 곳 말고는 눌리지 않게 막음
          if (blocking)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.deferToChild,
                onTap: () {},
                child: CustomPaint(painter: _Block(holes)),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: Material(type: MaterialType.transparency, child: Stack(children: items)),
            ),
          ),
          if (blocking && widget.onSkip != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 84,
              left: 0,
              right: 0,
              child: Center(
                child: Material(
                  color: Colors.white,
                  elevation: 2,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: widget.onSkip,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Text('안내 건너뛰기', style: TextStyle(color: Brand.sub, fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }

  List<Widget> _tip(Rect r, String text, Size size) {
    const gap = 12.0;
    final w = (size.width - 32).clamp(160.0, 300.0);
    final left = (r.center.dx - w / 2).clamp(16.0, size.width - w - 16);
    final arrowX = (r.center.dx - left).clamp(18.0, w - 18);
    final below = r.center.dy < size.height * 0.55;
    final bubble = Container(
      width: w,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Brand.main,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x401A1F36), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.45)),
    );
    final arrow = Padding(
      padding: EdgeInsets.only(left: arrowX - 8),
      child: CustomPaint(size: const Size(16, 8), painter: _Arrow(up: below)),
    );
    // 지도 가운데처럼 점 하나를 가리킬 때는 테두리 없이 말풍선만
    final dot = r.width < 20 && r.height < 20;
    return [
      // 반짝이는 테두리
      if (!dot) Positioned.fromRect(
        rect: r.inflate(5),
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (_, __) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Brand.main.withValues(alpha: 0.35 + 0.65 * _pulse.value), width: 2.5),
              boxShadow: [BoxShadow(color: Brand.main.withValues(alpha: 0.35 * _pulse.value), blurRadius: 16, spreadRadius: 2)],
            ),
          ),
        ),
      ),
      Positioned(
        left: left,
        top: below ? r.bottom + gap : null,
        bottom: below ? null : size.height - r.top + gap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: below ? [arrow, bubble] : [bubble, arrow],
        ),
      ),
    ];
  }
}

class _Arrow extends CustomPainter {
  _Arrow({required this.up});

  final bool up;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Path();
    if (up) {
      p
        ..moveTo(0, s.height)
        ..lineTo(s.width / 2, 0)
        ..lineTo(s.width, s.height);
    } else {
      p
        ..moveTo(0, 0)
        ..lineTo(s.width / 2, s.height)
        ..lineTo(s.width, 0);
    }
    canvas.drawPath(p..close(), Paint()..color = Brand.main);
  }

  @override
  bool shouldRepaint(_Arrow old) => old.up != up;
}

// 구멍(안내하는 곳)만 남기고 살짝 흐리게, 구멍 밖 터치는 막음
class _Block extends CustomPainter {
  _Block(this.holes);

  final List<Rect> holes;

  List<RRect> get _r => [for (final h in holes) RRect.fromRectAndRadius(h.inflate(8), const Radius.circular(14))];

  @override
  void paint(Canvas canvas, Size size) {
    var path = Path()..addRect(Offset.zero & size);
    for (final r in _r) {
      path = Path.combine(PathOperation.difference, path, Path()..addRRect(r));
    }
    canvas.drawPath(path, Paint()..color = const Color(0x221A1F36));
  }

  @override
  bool? hitTest(Offset position) => !_r.any((r) => r.contains(position));

  @override
  bool shouldRepaint(_Block old) => old.holes != holes;
}
