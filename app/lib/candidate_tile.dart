import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class CandidateTile extends StatelessWidget {
  const CandidateTile({super.key, required this.candidate, required this.selected, required this.onChanged});

  final Candidate candidate;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    const warn = TextStyle(color: Color(0xFFB85C00), fontSize: 12);
    final where = [c.region ?? c.address, if (c.timeSec != null) '영상 ${formatTime(c.timeSec!)}']
        .whereType<String>()
        .join(' · ');

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? Brand.main : Brand.line, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onChanged(!selected),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: selected, onChanged: (v) => onChanged(v ?? false)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    if (where.isNotEmpty) Text(where, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                    Text(c.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    if (c.todo != null) ...[
                      const SizedBox(height: 6),
                      TodoChip(text: c.todo!),
                    ],
                    for (final r in c.reasons)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('“$r”', style: const TextStyle(color: Color(0xFF4A5068), fontSize: 13, height: 1.4)),
                      ),
                    if (c.isGuess)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('가게 이름 없이 메뉴와 지역으로 찾은 곳이라 다를 수 있어요.', style: warn),
                      ),
                    if (c.noPlace)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('지도에서 위치를 찾지 못했어요.', style: warn),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 가고 싶은 이유를 줄인 할 일 한 줄 (예: 유자 시오라멘 먹기)
class TodoChip extends StatelessWidget {
  const TodoChip({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: Brand.soft, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: const TextStyle(color: Brand.main, fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }
}
