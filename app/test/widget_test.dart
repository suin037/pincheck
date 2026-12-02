import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pincheck/candidate_tile.dart';
import 'package:pincheck/models.dart';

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
