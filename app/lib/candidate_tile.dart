import 'package:flutter/material.dart';

import 'models.dart';

class CandidateTile extends StatelessWidget {
  const CandidateTile({super.key, required this.candidate, required this.selected, required this.onChanged});

  final Candidate candidate;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    final small = Theme.of(context).textTheme.bodySmall;
    final warn = small?.copyWith(color: Colors.orange.shade800);

    return CheckboxListTile(
      value: selected,
      onChanged: (v) => onChanged(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (c.address != null) Text(c.address!, style: small),
          for (final r in c.reasons) Text('· $r'),
          if (c.timeSec != null) Text('영상 ${formatTime(c.timeSec!)}', style: small),
          if (c.isGuess) Text('가게 이름 없이 메뉴와 지역으로 찾은 곳이라 다를 수 있어요', style: warn),
          if (c.noPlace) Text('지도에서 위치를 찾지 못했어요', style: warn),
        ],
      ),
    );
  }
}
