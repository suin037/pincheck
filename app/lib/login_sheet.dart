import 'package:flutter/material.dart';

import 'account.dart';
import 'api.dart';
import 'theme.dart';
import 'track.dart';

// 로그인 시트: 카카오, 구글, 이메일. 로그인하면 true. signUp이면 가입 화면으로 염
Future<bool> showLogin(BuildContext context, {required String from, bool signUp = false}) async {
  if (Account.user != null) return true;
  return await _open(context, from: from, signUp: signUp) == true;
}

// 처음 이름을 물을 때: 로그인하면 true, 이름만 적으면 그 이름, 닫으면 null
Future<Object?> showNameOrLogin(BuildContext context) => _open(context, from: 'name');

Future<Object?> _open(BuildContext context, {required String from, bool signUp = false}) {
  Track.log('login_view', screen: 'login', value: signUp ? '$from/signup' : from);
  return showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _LoginSheet(from: from, signUp: signUp),
  );
}

class _LoginSheet extends StatefulWidget {
  const _LoginSheet({required this.from, this.signUp = false});

  final String from;
  final bool signUp;

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  final _api = Api();
  final _mail = TextEditingController();
  final _pw = TextEditingController();
  final _nick = TextEditingController();
  bool get _start => widget.from == 'start';
  bool get _askName => widget.from == 'name';
  // 첫 화면에서는 로그인, 회원가입 어느 쪽을 눌러도 이메일 칸까지 펼친 같은 화면으로 엶
  late bool _email = _start || widget.signUp;
  late bool _signUp = !_start && widget.signUp;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _mail.dispose();
    _pw.dispose();
    _nick.dispose();
    super.dispose();
  }

  Future<void> _run(String how, Future<void> Function() login) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await login();
      // 웹 카카오는 페이지가 넘어가서 여기서 끝나지 않음
      if (Account.user != null) {
        Track.log('login', screen: 'login', value: '$how/${widget.from}');
        if (mounted) Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      final msg = Account.message(e);
      Track.log('login_fail', screen: 'login', value: how);
      if (mounted) setState(() => _error = msg);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _submitEmail() {
    final email = _mail.text.trim();
    final pw = _pw.text;
    if (email.isEmpty || pw.isEmpty) {
      setState(() => _error = '이메일과 비밀번호를 넣어 주세요.');
      return;
    }
    _run(_signUp ? 'email_new' : 'email',
        () => _signUp ? Account.emailSignUp(email, pw) : Account.emailSignIn(email, pw));
  }

  void _submitName() {
    final name = _nick.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '지도에 보일 이름을 적어 주세요.');
      return;
    }
    Track.log('name_only', screen: 'login');
    Navigator.pop(context, name);
  }

  Future<void> _reset() async {
    final email = _mail.text.trim();
    if (email.isEmpty) {
      setState(() => _error = '비밀번호를 받을 이메일을 먼저 넣어 주세요.');
      return;
    }
    try {
      await Account.resetPassword(email);
      setState(() {
        _error = null;
        // 가입하지 않은 이메일이어도 Firebase는 같은 응답을 줘서, 문장도 그에 맞춤
        _notice = '가입된 이메일이면 $email로 비밀번호를 다시 정하는 메일을 보냈어요. 메일함과 스팸함을 확인해 주세요.';
      });
    } catch (e) {
      setState(() => _error = Account.message(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).viewPadding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 14, 22, 22 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            const SizedBox(height: 16),
            // 첫 화면에서 열었을 때와 지도를 담은 뒤 열었을 때 문구를 나눔
            Text(_askName ? '지도에 보일 내 이름' : _start ? 'PinCheck 시작하기' : '내 지도 저장하기',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
                _askName
                    ? '카카오나 구글로 계속하면 이름이 자동으로 들어가고, 다른 기기에서도 이 지도를 열 수 있어요.'
                    : _start
                        ? '로그인하면 다른 기기에서 담은 지도도 그대로 불러와요.'
                        : '로그인하면 담은 곳이 계정에 저장돼서, 다른 폰이나 컴퓨터에서도 그대로 열 수 있어요.',
                style: const TextStyle(color: Brand.sub, height: 1.5)),
            const SizedBox(height: 18),
            _Button(
              label: '카카오로 계속하기',
              color: const Color(0xFFFEE500),
              text: const Color(0xFF191919),
              icon: const Icon(Icons.chat_bubble_rounded, size: 18, color: Color(0xFF191919)),
              onTap: _busy ? null : () => _run('kakao', () => Account.kakaoLogin(_api)),
            ),
            const SizedBox(height: 8),
            _Button(
              label: 'Google로 계속하기',
              color: Colors.white,
              text: Brand.ink,
              border: Brand.line,
              icon: const Text('G', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
              onTap: _busy ? null : () => _run('google', Account.google),
            ),
            const SizedBox(height: 8),
            if (!_email)
              TextButton(
                onPressed: _busy ? null : () => setState(() => _email = true),
                child: const Text('이메일로 계속하기'),
              )
            else ...[
              const SizedBox(height: 8),
              TextField(
                controller: _mail,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(hintText: '이메일 주소', isDense: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pw,
                obscureText: true,
                autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(hintText: _signUp ? '비밀번호 (6자 이상)' : '비밀번호', isDense: true),
                onSubmitted: (_) => _submitEmail(),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _busy ? null : _submitEmail,
                  child: Text(_signUp ? '가입하고 시작하기' : '로그인'),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _signUp = !_signUp),
                    child: Text(_signUp ? '이미 가입했어요' : '처음이에요 (가입하기)'),
                  ),
                  if (!_signUp)
                    TextButton(
                      onPressed: _busy ? null : _reset,
                      child: const Text('비밀번호를 잊었어요', style: TextStyle(color: Brand.sub)),
                    ),
                ],
              ),
            ],
            if (_askName && !_email) ...[
              const SizedBox(height: 6),
              const Text('또는 이름만 적기', style: TextStyle(color: Brand.sub, fontSize: 13)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nick,
                      maxLength: 20,
                      decoration: const InputDecoration(hintText: '예: 홍길동', isDense: true, counterText: ''),
                      onSubmitted: (_) => _submitName(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 46,
                    child: FilledButton(onPressed: _busy ? null : _submitName, child: const Text('확인')),
                  ),
                ],
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828), fontSize: 13)),
              ),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_notice!, style: const TextStyle(color: Color(0xFF2E7D32), fontSize: 13)),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context, _askName ? null : false),
              child: const Text('나중에 할게요', style: TextStyle(color: Brand.sub)),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('로그인하면 ', style: TextStyle(color: Brand.sub, fontSize: 12)),
                _Link('이용약관', () => openPolicy('terms.html')),
                const Text('과 ', style: TextStyle(color: Brand.sub, fontSize: 12)),
                _Link('개인정보 처리방침', () => openPolicy('privacy.html')),
                const Text('에 동의하게 돼요.', style: TextStyle(color: Brand.sub, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.color, required this.text, required this.icon, this.border, this.onTap});

  final String label;
  final Color color;
  final Color text;
  final Widget icon;
  final Color? border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: border == null
              ? null
              : BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: border!)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Text(label,
          style: const TextStyle(color: Brand.sub, fontSize: 12, decoration: TextDecoration.underline)),
    );
  }
}
