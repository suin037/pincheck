import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'candidate_tile.dart';
import 'models.dart';
import 'stamp.dart';
import 'theme.dart';
import 'track.dart';

// 장소 하나를 눌렀을 때: 누가 왜 담았는지, 원본 영상, 핀체크인 결과
class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.pin, this.trip});

  final Pin pin;
  final TripMap? trip;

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
                const SizedBox(height: 20),
                const Text('가고 싶은 이유', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (p.todo != null) TodoChip(text: p.todo!),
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
