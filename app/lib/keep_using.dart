import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';
import 'track.dart';

// 안드로이드 앱 받는 주소. 빌드할 때 바꿀 수 있음
const apkUrl = String.fromEnvironment('APK_URL', defaultValue: 'https://github.com/suin037/pincheck/releases/latest');

final _email = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

// 처음 담기를 마친 뒤 "계속 쓰고 싶다면" 안내: 앱 받기, 홈 화면에 추가, 소식 받기(이메일)
Future<void> showKeepUsing(BuildContext context, {required String from}) {
  Track.log('keep_view', screen: 'keep', value: from);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _KeepUsing(from: from),
  );
}

class _KeepUsing extends StatefulWidget {
  const _KeepUsing({required this.from});

  final String from;

  @override
  State<_KeepUsing> createState() => _KeepUsingState();
}

class _KeepUsingState extends State<_KeepUsing> {
  final _mail = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _mail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _mail.text.trim();
    if (!_email.hasMatch(email)) {
      setState(() => _error = '이메일 주소를 다시 확인해 주세요');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await sendSignup(email, widget.from);
    Track.log('signup', screen: 'keep', value: ok ? 'ok' : 'fail');
    if (mounted) {
      setState(() {
        _busy = false;
        _sent = ok;
        if (!ok) _error = '보내지 못했어요. 잠시 뒤 다시 해 주세요';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final android = !kIsWeb || defaultTargetPlatform == TargetPlatform.android;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 14, 22, 22 + MediaQuery.of(context).viewInsets.bottom),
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
          if (kIsWeb && android)
            _Option(
              icon: Icons.android_rounded,
              title: '안드로이드 앱 받기',
              body: '유튜브·인스타 공유 버튼으로 바로 담을 수 있어요',
              onTap: () {
                Track.log('apk_click', screen: 'keep', value: widget.from);
                launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication);
              },
            ),
          if (kIsWeb)
            _Option(
              icon: Icons.add_to_home_screen_rounded,
              title: '홈 화면에 추가하기',
              body: android
                  ? '크롬 오른쪽 위 ⋮ → "홈 화면에 추가"를 누르면 앱처럼 열려요'
                  : '사파리 아래 공유 버튼 → "홈 화면에 추가"를 누르면 앱처럼 열려요',
              onTap: () => Track.log('home_screen_tip', screen: 'keep', value: android ? 'android' : 'ios'),
            ),
          const SizedBox(height: 8),
          const Text('정식으로 열면 알려 드릴까요?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_sent)
            const Text('신청했어요. 정식으로 열면 이 메일로 알려 드릴게요.',
                style: TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.w600))
          else
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mail,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(hintText: '이메일 주소', isDense: true),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(80, 48)),
                  onPressed: _busy ? null : _send,
                  child: const Text('알림 받기'),
                ),
              ],
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828), fontSize: 13)),
            ),
          const SizedBox(height: 6),
          const Text('알림 외에는 쓰지 않아요', style: TextStyle(color: Brand.sub, fontSize: 12)),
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
