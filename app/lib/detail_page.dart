import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'candidate_tile.dart';
import 'models.dart';
import 'stamp.dart';
import 'theme.dart';
import 'track.dart';

// 장소 하나를 눌렀을 때: 누가 왜 담았는지, 원본 영상, 핀체크인 결과
class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.pin, this.trip, this.onRemove, this.onConfirm, this.onEditTodo});

  final Pin pin;
  final TripMap? trip;
  // 가고 싶은 이유 고치기. 서버가 돌려준 새 장소 정보를 받음
  final Future<Pin> Function(String todo)? onEditTodo;
  // 지도에서 빼기 (폐업한 곳 등). 성공하면 true로 닫힘
  final Future<void> Function()? onRemove;
  // 확인 필요로 나온 곳을 직접 확인했다고 바꾸기. 성공하면 'confirmed'로 닫힘
  final Future<void> Function()? onConfirm;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late Pin pin = widget.pin;

  TripMap? get trip => widget.trip;
  Future<void> Function()? get onRemove => widget.onRemove;
  Future<void> Function()? get onConfirm => widget.onConfirm;

  Future<void> _editTodo(BuildContext context) async {
    final ctl = TextEditingController(text: pin.todo ?? '');
    final checked = pin.verdict != Verdict.unchecked;
    final todo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가고 싶은 이유 고치기'),
        // 글자 수에 따라 창 너비가 바뀌지 않게 고정. 넘치는 글자는 입력 칸 안에서 옆으로 밀림
        content: SizedBox(
          width: 360,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctl,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(hintText: '예: 츠케멘 먹기'),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
            Text(
              checked ? '저장하면 바뀐 내용으로 바로 다시 확인해요.' : '핀체크인할 때 이 내용으로 확인해요.',
              style: const TextStyle(color: Brand.sub, fontSize: 12),
            ),
          ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('저장')),
        ],
      ),
    );
    final text = todo?.trim() ?? '';
    if (text.isEmpty || text == pin.todo || !context.mounted) return;
    // 다시 확인하는 동안 잠깐 기다리게 함
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 16),
          Flexible(child: Text(checked ? '바뀐 이유로 다시 확인하는 중이에요' : '저장하는 중이에요')),
        ]),
      ),
    );
    try {
      final updated = await widget.onEditTodo!(text);
      Track.log('todo_edit', screen: 'detail', value: checked ? 'rechecked' : 'saved');
      if (!context.mounted) return;
      Navigator.pop(context);
      setState(() => pin = updated);
    } catch (_) {
      if (!context.mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('고치지 못했어요. 잠시 뒤 다시 해 주세요.')));
    }
  }

  Future<void> _confirm(BuildContext context) async {
    final closed = pin.checkStatus == '종료';
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('갈 수 있는 곳으로 바꿀까요?'),
        content: Text(closed
            ? '구글 지도나 홈페이지에는 갈 수 없다고 나와요. 가게 SNS나 전화로 직접 확인해서 갈 수 있다면 바꿔 주세요.'
            : '직접 확인해서 괜찮다면 "갈 수 있어요"로 바꿔요. 다음 핀체크인에서 다른 문제가 새로 생기면 다시 알려 드려요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('바꾸기')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await onConfirm!();
      // 사용자가 판정을 뒤집은 기록. 핀체크인이 얼마나 틀렸는지 보는 데 씀
      Track.log('check_override', screen: 'detail', value: pin.checkStatus ?? '');
      if (context.mounted) Navigator.pop(context, 'confirmed');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('바꾸지 못했어요. 잠시 뒤 다시 해 주세요.')));
      }
    }
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('지도에서 뺄까요?'),
        content: Text('${pin.name}을(를) 이 여행 지도에서 빼요. 같이 쓰는 친구 지도에서도 빠져요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('빼기')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await onRemove!();
      Track.log('pin_remove', screen: 'detail', value: pin.checkStatus ?? 'unchecked');
      if (context.mounted) Navigator.pop(context, true);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('빼지 못했어요. 잠시 뒤 다시 해 주세요.')));
      }
    }
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final p = pin;
    final video = videoLink(p.sourceUrl, p.timeSec);
    final jump = canJumpInVideo(p.sourceUrl) && (p.timeSec ?? 0) > 2;
    final checkIn = trip?.checkInDate;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (p.place != null) Text(p.place!, style: const TextStyle(color: Brand.sub, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                          if (p.savedBy != null) ...[
                            const SizedBox(height: 4),
                            Text(p.createdAt == null ? '${p.savedBy}님이 담았어요.' : '${p.savedBy}님이 ${savedDay(p.createdAt)}에 담았어요.',
                                style: const TextStyle(color: Brand.sub, fontSize: 13)),
                          ],
                        ],
                      ),
                    ),
                    if (p.verdict == Verdict.unchecked)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          checkIn == null ? '핀체크인 전' : '핀체크인 ${checkIn.month}.${checkIn.day}',
                          style: const TextStyle(color: Brand.sub, fontSize: 12),
                        ),
                      )
                    else
                      SmallStamp(verdict: p.verdict, height: 42),
                  ],
                ),
                if (p.verdict != Verdict.unchecked && p.checkNote != null) ...[
                  const SizedBox(height: 12),
                  _note(p),
                ],
                if (p.verdict == Verdict.issue && onConfirm != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _confirm(context),
                      icon: const Icon(Icons.task_alt_rounded, size: 18),
                      label: const Text('직접 확인했어요, 갈 수 있어요'),
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Text('가고 싶은 이유', style: TextStyle(fontWeight: FontWeight.w700)),
                    if (widget.onEditTodo != null)
                      IconButton(
                        tooltip: '가고 싶은 이유 고치기',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.edit_outlined, size: 18, color: Brand.sub),
                        onPressed: () => _editTodo(context),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (p.todo != null)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      TodoChip(text: p.todo!),
                      if (p.todoByUser) const Text('직접 고침', style: TextStyle(color: Brand.sub, fontSize: 12)),
                    ],
                  ),
                for (final r in p.reasons)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('“$r”', style: const TextStyle(color: Color(0xFF4A5068), height: 1.5)),
                  ),
                if (video != null) ...[
                  const SizedBox(height: 16),
                  _linkCard(
                    icon: Icons.play_circle_fill_rounded,
                    title: jump ? '원본 영상 ${formatTime(p.timeSec!)}부터 보기' : '원본 영상 보기',
                    subtitle: '이 가게가 나온 장면으로 바로 가요.',
                    onTap: () {
                      Track.log('video_open', screen: 'detail', value: p.name);
                      _open(video);
                    },
                  ),
                ],
                if (p.mapsUrl != null) ...[
                  const SizedBox(height: 8),
                  _linkCard(
                    icon: Icons.map_rounded,
                    title: '구글 지도에서 보기',
                    subtitle: p.address ?? '정확한 위치와 길찾기',
                    onTap: () {
                      Track.log('maps_open', screen: 'detail', value: p.name);
                      _open(p.mapsUrl!);
                    },
                  ),
                ],
                if (onRemove != null) ...[
                  const SizedBox(height: 20),
                  // 갈 수 없게 된 곳은 눈에 띄게, 나머지는 작게
                  p.verdict == Verdict.issue
                      ? OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFC62828),
                            side: const BorderSide(color: Color(0xFFC62828)),
                            minimumSize: const Size(double.infinity, 50),
                          ),
                          onPressed: () => _remove(context),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('갈 수 없는 곳이니 지도에서 빼기'),
                        )
                      : Center(
                          child: TextButton(
                            onPressed: () => _remove(context),
                            child: const Text('이 곳 지도에서 빼기', style: TextStyle(color: Brand.sub)),
                          ),
                        ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _note(Pin p) {
    final color = verdictColors[p.verdict]!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p.checkNote!, style: TextStyle(color: color, fontWeight: FontWeight.w600, height: 1.45)),
          if (p.checkSource != null)
            GestureDetector(
              onTap: () {
                Track.log('source_open', screen: 'detail', value: p.name);
                _open(p.checkSource!);
              },
              child: const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('확인한 곳 열기', style: TextStyle(color: Brand.main, fontSize: 13)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _linkCard({required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Brand.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: Brand.main, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(subtitle, style: const TextStyle(color: Brand.sub, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Brand.sub),
            ],
          ),
        ),
      ),
    );
  }
}
