import 'package:flutter/material.dart';

import 'theme.dart';

// 실제 화면 위에서 눌러 볼 곳만 밝게 비추고 말풍선을 띄우는 덮개
// passThrough면 비춘 곳을 실제로 누를 수 있고, 아니면 아무 데나 누르면 onTap
class Coach extends StatefulWidget {
  const Coach({
    super.key,
    required this.child,
    this.target,
    this.text = '',
    this.passThrough = true,
    this.onTap,
  });

  final Widget child;
  final GlobalKey? target;
  final String text;
  final bool passThrough;
  final VoidCallback? onTap;

  @override
  State<Coach> createState() => _CoachState();
}

class _CoachState extends State<Coach> with SingleTickerProviderStateMixin {
  Rect? _rect;
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  // 화면이 그려진 뒤 대상 위치를 재고, 바뀌었으면 다시 그림
  void _measure() {
    if (!mounted) return;
    Rect? r;
    final t = widget.target?.currentContext?.findRenderObject();
    final me = context.findRenderObject();
    if (t is RenderBox && me is RenderBox && t.attached && t.hasSize) {
      r = t.localToGlobal(Offset.zero, ancestor: me) & t.size;
    }
    final a = _rect;
    final same = (r == null || a == null)
        ? r == a
        : (r.left - a.left).abs() < 0.5 &&
            (r.top - a.top).abs() < 0.5 &&
            (r.width - a.width).abs() < 0.5 &&
            (r.height - a.height).abs() < 0.5;
    if (!same) setState(() => _rect = r);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.target != null) WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final r = widget.target == null ? null : _rect;
    return LayoutBuilder(builder: (context, box) {
      final below = r != null && r.center.dy < box.maxHeight * 0.55;
      return Stack(
        children: [
          widget.child,
          if (r != null) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.deferToChild,
                onTap: widget.onTap,
                child: CustomPaint(painter: _Dim(r, widget.passThrough)),
              ),
            ),
            Positioned(
              left: r.center.dx - 30,
              top: r.center.dy - 30,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) => Transform.scale(
                    scale: 0.6 + 0.7 * _pulse.value,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Brand.main.withValues(alpha: 1 - _pulse.value), width: 3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              top: below ? r.bottom + 14 : null,
              bottom: below ? null : box.maxHeight - r.top + 14,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 16)],
                    ),
                    child: Text(
                      widget.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w600, height: 1.5),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    });
  }
}

class _Dim extends CustomPainter {
  _Dim(this.hole, this.passThrough);

  final Rect hole;
  final bool passThrough;

  RRect get _r => RRect.fromRectAndRadius(hole.inflate(6), const Radius.circular(14));

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final cut = Path()..addRRect(_r);
    canvas.drawPath(Path.combine(PathOperation.difference, all, cut), Paint()..color = Colors.black.withValues(alpha: 0.6));
    canvas.drawRRect(
      _r,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  // 비춘 곳은 아래 실제 버튼이 눌리게 통과
  @override
  bool? hitTest(Offset position) => passThrough ? !_r.contains(position) : true;

  @override
  bool shouldRepaint(_Dim old) => old.hole != hole || old.passThrough != passThrough;
}
