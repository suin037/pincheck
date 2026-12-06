import 'package:flutter/material.dart';

import 'models.dart';

const verdictColors = {
  Verdict.ok: Color(0xFF2E7D32),
  Verdict.issue: Color(0xFFC62828),
  Verdict.unknown: Color(0xFF7D8496),
  Verdict.unchecked: Color(0xFF0047AB),
};

const _names = {
  Verdict.ok: 'ok',
  Verdict.issue: 'issue',
  Verdict.unknown: 'unknown',
};

// 카드에 찍는 작은 사각 도장. 핀체크인 전에는 아무것도 안 찍음
class SmallStamp extends StatelessWidget {
  const SmallStamp({super.key, required this.verdict, this.height = 40});

  final Verdict verdict;
  final double height;

  @override
  Widget build(BuildContext context) {
    final name = _names[verdict];
    if (name == null) return const SizedBox.shrink();
    return Semantics(
      label: verdictLabel(verdict),
      child: Image.asset('assets/stamps/a_$name.png', height: height),
    );
  }
}

// 핀체크인할 때 크게 찍는 원형 도장. 날짜는 그림 아래 빈 칸에 글자로 얹음
class BigStamp extends StatelessWidget {
  const BigStamp({super.key, this.verdict, this.date, this.width = 160});

  // null이면 핀체크인 전 CHECK-IN 도장
  final Verdict? verdict;
  final DateTime? date;
  final double width;

  @override
  Widget build(BuildContext context) {
    final v = verdict;
    final file = v == null ? 'checkin' : (_names[v] ?? 'unknown');
    final color = v == null ? verdictColors[Verdict.unchecked]! : verdictColors[v]!;
    final height = width * 0.8;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned.fill(child: Image.asset('assets/stamps/c_$file.png', fit: BoxFit.contain)),
          if (date != null)
            Positioned(
              left: 0,
              right: 0,
              top: height * 0.70,
              child: Text(
                '${date!.month}.${date!.day}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color.withValues(alpha: 0.9),
                  fontSize: width * 0.065,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
