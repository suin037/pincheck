"""PinCheck 런칭 데이터 분석 (기말 XyZ 가설 검정)

가설: PinCheck 링크를 보고 들어온 유니크 사용자의 30% 이상은 영상 링크로 장소를 1곳 이상 지도에 담을 것이다.
H0: p = 0.30, H1: p < 0.30 (왼쪽 단측, 유의수준 0.05)

데이터: 구글시트 PinCheck_DB의 app_events 탭을 CSV로 내려받은 파일
사용법: python analyze_events.py app_events.csv --exclude 본인id,테스트id --since "2026-12-07 00:00:00"
"""
import argparse
import csv
import math
from collections import Counter, defaultdict

FUNNEL = ["open", "find_open", "analyze", "candidates", "saved", "depart_set", "checkin_start"]


def binom_less(k, n, p):
    return sum(math.comb(n, i) * p**i * (1 - p) ** (n - i) for i in range(k + 1))


def z_less(k, n, p):
    z = (k / n - p) / math.sqrt(p * (1 - p) / n)
    return z, 0.5 * (1 + math.erf(z / math.sqrt(2)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csv")
    ap.add_argument("--exclude", default="", help="뺄 기기 id(쉼표로 구분): 본인, 테스트 기기")
    ap.add_argument("--since", default="", help="이 시각 이후 기록만 (예: 2026-12-07 00:00:00)")
    ap.add_argument("--p0", type=float, default=0.30)
    ap.add_argument("--change-at", default="", help="시작 선택지를 배포한 시각 (예: 2026-12-07 21:30:00)")
    args = ap.parse_args()
    skip = {x.strip() for x in args.exclude.split(",") if x.strip()}

    rows = []
    with open(args.csv, encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            # 앱에서 초기화한 기기(데모·촬영용)는 id가 dev로 시작해서 자동으로 뺌
            if r["id"] in skip or r["id"].startswith("dev") or (args.since and r["time_stamp"] < args.since):
                continue
            rows.append(r)

    users = defaultdict(lambda: {"utm": "", "device": "", "events": Counter(), "own": False, "invited": False, "choice": "", "first": ""})
    for r in rows:
        u = users[r["id"]]
        u["utm"] = u["utm"] or r.get("utm", "")
        u["device"] = u["device"] or r.get("device", "")
        u["events"][r["event"]] += 1
        u["first"] = u["first"] or r["time_stamp"]
        if r["event"] == "start_choice":
            u["choice"] = r.get("value", "")
        if r["event"] == "saved" and r.get("value", "").endswith("own"):
            u["own"] = True
        # 친구가 보낸 초대 링크(?map=)로 처음 들어온 사람
        if r["event"] == "open" and r.get("value") == "invited":
            u["invited"] = True

    # 주 검정은 들어온 사람 전부(홍보 링크·직접·친구 초대). 초대로 온 사람 수는 아래에서 따로 보여 주기만 함
    opened = {i: u for i, u in users.items() if u["events"]["open"]}
    invited = {i: u for i, u in opened.items() if u["invited"] and not u["utm"]}
    n = len(opened)
    k = sum(1 for u in opened.values() if u["events"]["saved"])

    print(f"기록 {len(rows)}줄, 유니크 사용자 {n}명\n")
    print("퍼널 (그 행동을 한 번이라도 한 사람 수)")
    for step in FUNNEL:
        c = sum(1 for u in opened.values() if u["events"][step])
        print(f"  {step:14s} {c:3d}명  {c / n:.0%}" if n else f"  {step:14s} 0명")

    if n:
        z, pz = z_less(k, n, args.p0)
        print(f"\n[가설 검정] 성공(1곳 이상 담음) {k}/{n} = {k / n:.1%}, H0 p = {args.p0:.0%} (왼쪽 단측)")
        print(f"  z검정: z = {z:.2f}, p = {pz:.4f}")
        print(f"  이항 정확검정: p = {binom_less(k, n, args.p0):.4f}")
        print("  → p < 0.05 이면 H0 기각(30%에 못 미침), 아니면 H0를 기각하지 못함")
        ko = sum(1 for u in opened.values() if u["own"])
        print(f"\n[추가 분석] 예시가 아닌 자기 링크로 담은 사람 {ko}/{n} = {ko / n:.1%}")
        print("\n[계속 쓰겠다는 신호 (가설 아님)]")
        for ev, name in [("onboard_done", "온보딩 끝까지"), ("onboard_skip", "온보딩 건너뜀"), ("keep_view", "계속 쓰기 안내 봄"),
                         ("apk_click", "앱 받기 누름"), ("home_screen_tip", "홈 화면 추가 안내 누름"), ("signup", "이용권 이메일 남김")]:
            print(f"  {name:16s} {sum(1 for u in opened.values() if u['events'][ev])}명")

        # 12/7 저녁에 추가한 '직접 해 보기 / 이용권과 앱 받기' 선택지. 추가 전후로 나눠서 봄
        if any(u["events"]["start_choice_view"] for u in opened.values()):
            print("\n[시작 선택지 (12/7 저녁 추가, 참고용)] 선택 → 성공/사용자")
            ch = defaultdict(lambda: [0, 0])
            for u in opened.values():
                if u["events"]["start_choice_view"]:
                    ch[u["choice"] or "(기록 없음)"][0] += 1
                    ch[u["choice"] or "(기록 없음)"][1] += int(u["events"]["saved"] > 0)
            for c, (cn, ck) in sorted(ch.items()):
                print(f"  {c:12s} {ck}/{cn}")
            if args.change_at:
                for label, grp in [("추가 전", [u for u in opened.values() if u["first"] < args.change_at]),
                                   ("추가 후", [u for u in opened.values() if u["first"] >= args.change_at])]:
                    g = sum(1 for u in grp if u["events"]["saved"])
                    print(f"  {label} 처음 들어온 사람 성공 {g}/{len(grp)}")

        print("\n[채널별] 성공/사용자")
        by = defaultdict(lambda: [0, 0])
        for u in opened.values():
            key = u["utm"] or ("(초대)" if u["invited"] else "(직접)")
            by[key][0] += 1
            by[key][1] += int(u["events"]["saved"] > 0)
        for ch, (cn, ck) in sorted(by.items()):
            print(f"  {ch:12s} {ck}/{cn}")

        print("\n[기기별] 성공/사용자")
        dev = defaultdict(lambda: [0, 0])
        for u in opened.values():
            dev[u["device"] or "(없음)"][0] += 1
            dev[u["device"] or "(없음)"][1] += int(u["events"]["saved"] > 0)
        for d, (cn, ck) in sorted(dev.items()):
            print(f"  {d:12s} {ck}/{cn}")

    print("\n[친구 초대 (주 검정에 포함, 참고용)]")
    inviters = sum(1 for u in opened.values() if u["events"]["invite_copy"])
    ki = sum(1 for u in invited.values() if u["events"]["saved"])
    print(f"  초대 링크를 복사한 사람 {inviters}명 → 초대로 들어온 사람 {len(invited)}명, 그중 직접 담은 사람 {ki}명")

    print("\n[행동별 횟수]")
    for ev, c in Counter(r["event"] for r in rows).most_common():
        print(f"  {ev:16s} {c}")

    print("\n[장소 상세를 어디서 열었나]", dict(Counter(r["value"] for r in rows if r["event"] == "detail_open")))
    print("[원본 영상을 어디서 눌렀나]", dict(Counter(r["screen"] for r in rows if r["event"] == "video_open")))
    print("[목록 스크롤 깊이(%)]", dict(Counter(r["value"] for r in rows if r["event"] == "scroll")))
    print("[링크 종류]", dict(Counter(r["value"] for r in rows if r["event"] == "analyze")))

    with open("users_summary.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["id", "utm", "device", *FUNNEL, "success"])
        for i, u in opened.items():
            w.writerow([i, u["utm"], u["device"], *[u["events"][s] for s in FUNNEL], int(u["events"]["saved"] > 0)])
    print("\n사람별 요약은 users_summary.csv 에 저장")


if __name__ == "__main__":
    main()
