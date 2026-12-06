import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pincheck/candidate_tile.dart';
import 'package:pincheck/invite.dart';
import 'package:pincheck/models.dart';
import 'package:pincheck/share.dart';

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
    expect(p.checkNote, '지금 영업 중이에요.');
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

  test('서버 상태 4가지를 화면에서는 3색으로 묶는다', () {
    expect(verdictOf('유효'), Verdict.ok);
    expect(verdictOf('종료'), Verdict.issue);
    expect(verdictOf('변경'), Verdict.issue);
    expect(verdictOf('확인 불가'), Verdict.unknown);
    expect(verdictOf(null), Verdict.unchecked);
    expect(verdictLabel(Verdict.issue), '확인 필요');
  });

  test('여행 지도는 기간과 핀체크인하는 날을 계산한다', () {
    final t = TripMap.fromJson({'id': 'a', 'name': '일본 여행', 'city': '도쿄', 'depart_on': '2026-12-18', 'return_on': '2026-12-21'});
    expect(t.period, '12/18 – 12/21 · 도쿄');
    expect(t.daysLeft(DateTime(2026, 12, 6)), 12);
    expect(t.isCheckInDay(DateTime(2026, 12, 6)), isFalse);
    expect(t.isCheckInDay(DateTime(2026, 12, 17)), isTrue);
    expect(t.checkInDate, DateTime(2026, 12, 17));
    expect(TripMap.fromJson({'id': 'b', 'name': 'x'}).period, '출발일을 정해 주세요.');
    expect(t.checkInLabel, '출발 하루 전');

    // 일주일 전에 확인하고 싶으면 핀체크인 날을 바꿀 수 있고, 그날부터 출발일까지 열림
    final week = TripMap.fromJson({'id': 'c', 'name': '도쿄', 'depart_on': '2026-12-18', 'check_on': '2026-12-11'});
    expect(week.checkInLabel, '출발 7일 전');
    expect(week.isCheckInDay(DateTime(2026, 12, 10)), isFalse);
    expect(week.isCheckInDay(DateTime(2026, 12, 11)), isTrue);
    expect(week.isCheckInDay(DateTime(2026, 12, 19)), isFalse);
  });

  test('원본 영상은 가게가 나온 장면 2초 전부터 연다', () {
    expect(videoLink('https://youtube.com/shorts/hjEYscNRmMY?si=abc', 12),
        'https://www.youtube.com/watch?v=hjEYscNRmMY&t=10s');
    expect(videoLink('https://youtu.be/3aC9jRjOZSk', 1), 'https://www.youtube.com/watch?v=3aC9jRjOZSk');
    expect(videoLink('https://www.instagram.com/reel/DZxFL22OBEz/', 30), 'https://www.instagram.com/reel/DZxFL22OBEz/');
    expect(canJumpInVideo('https://www.instagram.com/reel/x/'), isFalse);
  });

  test('핀은 할 일 한 줄과 도시·동네를 보여 준다', () {
    final p = Pin.fromJson({
      'id': 'a',
      'name': '라멘 FeeL',
      'reasons': ['유자 향이 확 올라오는 시오라멘'],
      'todo': '유자 시오라멘 먹기',
      'city': '도쿄',
      'town': '신주쿠',
      'saved_by_ids': ['f00d'],
    });
    expect(p.headline, '유자 시오라멘 먹기');
    expect(p.place, '도쿄 · 신주쿠');
    expect(p.savedByIds, ['f00d']);
    expect(Pin.fromJson({'id': 'b', 'name': 'x', 'reasons': ['야키카레']}).headline, '야키카레');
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
    expect(find.text('“로바타야키를 눈앞에서 구워 줌”'), findsOneWidget);
    expect(find.text('지도에서 위치를 찾지 못했어요.'), findsOneWidget);
  });
}
