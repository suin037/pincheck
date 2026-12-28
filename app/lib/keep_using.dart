import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'login_sheet.dart';
import 'theme.dart';
import 'track.dart';

// 안드로이드 앱 받는 주소. 빌드할 때 바꿀 수 있음
const apkUrl = String.fromEnvironment('APK_URL', defaultValue: 'https://github.com/suin037/pincheck/releases/latest');

// 처음 담기를 마친 뒤 "계속 쓰고 싶다면" 안내: 로그인, 앱 받기, 홈 화면에 추가
Future<void> showKeepUsing(BuildContext context, {required String from}) {
  Track.log('keep_view', screen: 'keep', value: from);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => _KeepUsing(
      from: from,
      onLogin: Account.user != null
          ? null
          : () {
              Navigator.pop(sheet);
              showLogin(context, from: 'keep_$from');
            },
    ),
  );
}

class _KeepUsing extends StatelessWidget {
  const _KeepUsing({required this.from, this.onLogin});

  final String from;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    // 웹에서 연 기기에 맞춰 안내: 안드로이드는 앱 받기, 아이폰은 사파리 홈 화면 추가, 컴퓨터는 둘 다
    final os = defaultTargetPlatform;
    final android = kIsWeb && os == TargetPlatform.android;
    final ios = kIsWeb && os == TargetPlatform.iOS;
    final desktop = kIsWeb && !android && !ios;
    return Padding(
      // 안드로이드 아래 버튼 줄에 가리지 않게 시스템 여백만큼 띄움
      padding: EdgeInsets.fromLTRB(22, 14, 22, 22 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).viewPadding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          const SizedBox(height: 16),
          const Text('여행 갈 때 계속 쓰고 싶다면', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('담은 곳은 이 기기에 그대로 남아요. 출발 전에 핀체크인으로 다시 만나요.',
              style: TextStyle(color: Brand.sub, height: 1.5)),
          const SizedBox(height: 16),
          if (onLogin != null)
            _Option(
              icon: Icons.cloud_upload_rounded,
              title: '로그인하고 내 지도 저장하기',
              body: '카카오, 구글, 이메일로 로그인하면 다른 기기에서도 이 지도를 그대로 열 수 있어요.',
              onTap: onLogin!,
            ),
          if (android || desktop)
            _Option(
              icon: Icons.android_rounded,
              title: '안드로이드 앱 받기',
              body: desktop
                  ? '안드로이드폰에서 받으면 유튜브·인스타 공유 버튼으로 바로 담을 수 있어요.'
                  : '설치하면 유튜브·인스타 공유 버튼으로 바로 담을 수 있어요.',
              onTap: () {
                Track.log('apk_click', screen: 'keep', value: from);
                launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication);
              },
            ),
          if (android)
            _Option(
              icon: Icons.add_to_home_screen_rounded,
              title: '설치 없이 홈 화면에 추가하기',
              body: '크롬 오른쪽 위 ⋮ → "홈 화면에 추가"를 누르면 앱처럼 열려요.',
              onTap: () => Track.log('home_screen_tip', screen: 'keep', value: 'android'),
            ),
          if (ios || desktop)
            _Option(
              icon: Icons.add_to_home_screen_rounded,
              title: desktop ? '아이폰은 홈 화면에 추가하기' : '홈 화면에 추가하기',
              body: '사파리 아래 공유 버튼 → "홈 화면에 추가"를 누르면 앱처럼 열려요.',
              onTap: () => Track.log('home_screen_tip', screen: 'keep', value: desktop ? 'desktop' : 'ios'),
            ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.title, required this.body, required this.onTap});

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Brand.fill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: Brand.main, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(body, style: const TextStyle(color: Brand.sub, fontSize: 13, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
