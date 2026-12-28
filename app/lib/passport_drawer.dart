import 'package:flutter/material.dart';

import 'account.dart';
import 'models.dart';
import 'theme.dart';

// 왼쪽 "내 여권" 패널: 내 이름, 여행 지도 목록, 친구와 같이 하기
class PassportDrawer extends StatelessWidget {
  const PassportDrawer({
    super.key,
    required this.nickname,
    required this.account,
    required this.trips,
    required this.currentId,
    required this.onOpen,
    required this.onNew,
    required this.onInvite,
    required this.onJoin,
    required this.onRename,
    required this.onKeep,
    required this.onLogin,
    required this.onLogout,
    required this.onDeleteAccount,
    required this.onReset,
  });

  final String? nickname;
  // 로그인한 방법 (카카오, Google, 이메일 주소). 로그인 안 했으면 null
  final String? account;
  final List<TripMap> trips;
  final String? currentId;
  final ValueChanged<TripMap> onOpen;
  final VoidCallback onNew;
  final VoidCallback onInvite;
  final VoidCallback onJoin;
  final VoidCallback onRename;
  final VoidCallback onKeep;
  final VoidCallback onLogin;
  final VoidCallback onLogout;
  final VoidCallback onDeleteAccount;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final name = nickname ?? '여행자';
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              decoration: const BoxDecoration(
                color: Brand.main,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(6),
                  bottomLeft: Radius.circular(6),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
                    child: Text(name.characters.first,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('PASSPORT', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2)),
                        Text('$name의 여권',
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '내 이름 바꾸기',
                    onPressed: onRename,
                    icon: const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('내 여행 지도', style: TextStyle(color: Brand.sub, fontWeight: FontWeight.w700)),
            ),
            for (final t in trips)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TripTile(trip: t, current: t.id == currentId, onTap: () => onOpen(t)),
              ),
            OutlinedButton.icon(
              onPressed: onNew,
              icon: const Icon(Icons.add_rounded),
              label: const Text('새 여행 지도'),
            ),
            const SizedBox(height: 16),
            const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.person_add_alt_1_rounded, color: Brand.main),
              title: const Text('친구 초대 링크 보내기'),
              onTap: onInvite,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.link_rounded, color: Brand.main),
              title: const Text('초대받은 지도 열기'),
              onTap: onJoin,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.download_rounded, color: Brand.main),
              title: const Text('앱 받기 · 홈 화면에 추가'),
              onTap: onKeep,
            ),
            const SizedBox(height: 24),
            const Divider(),
            if (account == null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.cloud_upload_rounded, color: Brand.main),
                title: const Text('로그인하고 내 지도 저장하기'),
                subtitle: const Text('다른 기기에서도 같은 지도를 열 수 있어요.', style: TextStyle(fontSize: 12)),
                onTap: onLogin,
              )
            else
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.verified_user_rounded, color: Brand.main),
                title: Text('$account 계정으로 로그인됨'),
                trailing: TextButton(onPressed: onLogout, child: const Text('로그아웃')),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.restart_alt_rounded, color: Brand.sub),
              title: const Text('처음부터 다시 (초기화)', style: TextStyle(color: Brand.sub)),
              onTap: onReset,
            ),
            if (account != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.person_remove_outlined, color: Brand.sub),
                title: const Text('회원 탈퇴', style: TextStyle(color: Brand.sub)),
                onTap: onDeleteAccount,
              ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () => openPolicy('terms.html'),
                  child: const Text('이용약관', style: TextStyle(color: Brand.sub, fontSize: 12)),
                ),
                const Text('·', style: TextStyle(color: Brand.sub)),
                TextButton(
                  onPressed: () => openPolicy('privacy.html'),
                  child: const Text('개인정보 처리방침', style: TextStyle(color: Brand.sub, fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripTile extends StatelessWidget {
  const _TripTile({required this.trip, required this.current, required this.onTap});

  final TripMap trip;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: current ? Brand.main : Brand.line, width: current ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(trip.period, style: const TextStyle(color: Brand.sub, fontSize: 12))),
                  if (current)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Brand.soft, borderRadius: BorderRadius.circular(6)),
                      child: const Text('지금 보는 지도',
                          style: TextStyle(color: Brand.main, fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(trip.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
