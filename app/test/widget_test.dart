import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pincheck/candidate_tile.dart';
import 'package:pincheck/invite.dart';
import 'package:pincheck/models.dart';
import 'package:pincheck/share.dart';
import 'package:pincheck/status_badge.dart';

void main() {
  test('서버 후보 JSON을 화면용으로 바꾼다', () {
    final c = Candidate.fromJson({
      'cid': 0,
      'name': null,
      'reasons': ['야키카레'],
      'time_sec': 65,
      'default_selected': true,
      'place_is_guess': true,
      'place': {'display_name': '베어 프루츠', 'address': '기타큐슈 모지코'},
    });
    expect(c.title, '베어 프루츠');
    expect(c.address, '기타큐슈 모지코');
    expect(c.isGuess, isTrue);
    expect(formatTime(c.timeSec!), '1:05');
  });

  test('핀은 위치가 있을 때만 지도에 올린다', () {
    final a = Pin.fromJson({'id': 'a', 'name': '스시로', 'place': {'lat': 33.88, 'lng': 130.88}});
    final b = Pin.fromJson({'id': 'b', 'name': '시모노세키', 'place': null});
    expect(a.hasPosition, isTrue);
    expect(a.lat, 33.88);
    expect(b.hasPosition, isFalse);
  });

  test('확인 결과에 안내 문구와 출처를 붙인다', () {
    final p = Pin.fromJson({
      'id': 'a',
      'name': '스시로',
      'check_status': '유효',
      'check_detail': {'source': 'https://maps.google.com/?cid=1'},
      'place': {'short_address': '고쿠라키타구 교마치', 'address': '긴 주소'},
    });
    expect(p.address, '고쿠라키타구 교마치');
    expect(p.checkNote, '지금 영업 중이에요');
    expect(p.checkSource, 'https://maps.google.com/?cid=1');

    final changed = Pin.fromJson({
      'id': 'b',
      'name': '카레혼포',
      'check_status': '변경',
      'check_detail': {'reason': '저장할 때와 영업시간이 달라졌다'},
    });
    expect(changed.checkNote, '저장할 때와 영업시간이 달라졌다');
  });

  test('초대 링크나 지도 코드에서 지도 id를 꺼낸다', () {
    expect(parseMapCode('https://pincheck.netlify.app/?map=3da75e00'), '3da75e00');
    expect(parseMapCode(' 3DA75E00 '), '3da75e00');
    expect(parseMapCode('https://www.youtube.com/shorts/3aC9jRjOZSk'), isNull);
    expect(inviteLink('3da75e00'), '3da75e00');
  });

  test('공유한 글에서 첫 링크만 꺼낸다', () {
    expect(firstUrl('도쿄 맛집 9곳 https://youtube.com/shorts/hjEYscNRmMY?si=abc'),
        'https://youtube.com/shorts/hjEYscNRmMY?si=abc');
    expect(firstUrl('링크 없음'), isNull);
    expect(firstUrl(null), isNull);
  });

  testWidgets('상태 배지는 확인 결과가 있을 때만 보인다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Column(children: [StatusBadge(status: '종료'), StatusBadge(status: null)])),
    ));
    expect(find.text('종료'), findsOneWidget);
  });

  testWidgets('후보에 이름과 가고 싶은 이유가 보인다', (tester) async {
    final c = Candidate.fromJson({
      'cid': 1,
      'name': '뉴로바타 카타나쇼쿠도',
      'reasons': ['로바타야키를 눈앞에서 구워 줌'],
      'default_selected': true,
      'place': null,
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CandidateTile(candidate: c, selected: true, onChanged: (_) {})),
    ));
    expect(find.text('뉴로바타 카타나쇼쿠도'), findsOneWidget);
    expect(find.text('· 로바타야키를 눈앞에서 구워 줌'), findsOneWidget);
    expect(find.text('지도에서 위치를 찾지 못했어요'), findsOneWidget);
  });
}
