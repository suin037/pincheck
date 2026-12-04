import 'package:flutter/material.dart';

// 지도 핀 색과 맞춤: 확인 전 남색, 유효 초록, 변경 주황, 종료 빨강, 확인 불가 보라
const statusColors = {
  '유효': Color(0xFF2E7D32),
  '변경': Color(0xFFEF6C00),
  '종료': Color(0xFFC62828),
  '확인 불가': Color(0xFF6A1B9A),
};

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null) return const SizedBox.shrink();
    final color = statusColors[s] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(s, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}
