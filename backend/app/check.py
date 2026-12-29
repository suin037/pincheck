from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta

from . import budget, db, places, verify

# 폐업은 종료, 임시 휴업은 변경
STATUS_MAP = {
    "OPERATIONAL": "유효",
    "CLOSED_PERMANENTLY": "종료",
    "CLOSED_TEMPORARILY": "변경",
}
# 영업 중이어도 가고 싶은 이유(메뉴, 기간 한정)가 끝났으면 종료로 봄
VERDICT_MAP = {"가능": "유효", "끝남": "종료", "바뀜": "변경"}


WEEKDAY = "월화수목금토일"


def trip_days(trip: dict | None) -> list[date]:
    # 여행 기간의 날짜들. 돌아오는 날이 없으면 출발일 하루, 출발일도 없으면 빈 목록
    try:
        start = date.fromisoformat((trip or {}).get("depart_on") or "")
    except ValueError:
        return []
    try:
        end = date.fromisoformat((trip or {}).get("return_on") or "")
    except ValueError:
        end = start
    if end < start or (end - start).days > 30:
        end = start
    return [start + timedelta(days=i) for i in range((end - start).days + 1)]


def closed_days(open_days: list[int] | None, days: list[date], open_dates: list[str] | None = None,
                today: date | None = None) -> list[str]:
    # 앞으로 7일 안의 날짜는 실제 영업 날짜(특별 휴무 포함)로, 그 뒤는 정기 영업 요일로 봄
    # Places는 일요일이 0, 파이썬은 월요일이 0
    today = today or date.today()
    out = []
    for d in days:
        if open_dates is not None and today <= d < today + timedelta(days=7):
            closed = d.isoformat() not in open_dates
        elif open_days is not None:
            closed = (d.weekday() + 1) % 7 not in open_days
        else:
            closed = False
        if closed:
            out.append(f"{d.month}/{d.day}({WEEKDAY[d.weekday()]})")
    return out


def short_days(labels: list[str], days: list[date]) -> str:
    # 쉬는 날을 하나씩 늘어놓지 않고, 이어지는 날은 "12/31(목)~1/3(일)"로 줄임
    by_label = {f"{d.month}/{d.day}({WEEKDAY[d.weekday()]})": d for d in days}
    picked = [by_label[x] for x in labels if x in by_label]
    if not picked:
        return ", ".join(labels)
    groups, start, prev = [], picked[0], picked[0]
    for d in picked[1:] + [None]:
        if d is not None and (d - prev).days == 1:
            prev = d
            continue
        fmt = lambda x: f"{x.month}/{x.day}({WEEKDAY[x.weekday()]})"
        groups.append(fmt(start) if start == prev else f"{fmt(start)}~{fmt(prev)}")
        if d is not None:
            start = prev = d
    return ", ".join(groups)


def _eun(word: str) -> str:
    # 받침이 있으면 "은", 없으면 "는"
    last = word.rstrip(")")[-1]
    return "은" if "가" <= last <= "힣" and (ord(last) - 0xAC00) % 28 else "는"


def check_pin(pin: dict, trip: dict | None = None) -> tuple[str, dict]:
    saved = pin.get("place") or {}
    try:
        if saved.get("place_id"):
            current = places.get_place(saved["place_id"])
        else:
            current = places.search_place(places.build_query(pin))
    except budget.BudgetExceeded as e:
        return "확인 불가", {"reason": str(e)}
    except Exception as e:
        return "확인 불가", {"reason": "지도 정보를 불러오지 못했어요.", "error": str(e)[:150]}

    if not current:
        return "확인 불가", {"reason": "지도에서 가게 정보를 찾지 못했어요."}

    status = STATUS_MAP.get(current.get("business_status") or "", "확인 불가")
    detail = {
        "business_status": current.get("business_status"),
        "opening_hours": current.get("opening_hours"),
        "source": current.get("maps_url"),
        "website": current.get("website"),
    }
    if status == "유효":
        status = _check_reason(pin, current, detail, trip)
    # 정기 휴무는 오늘이 아니라 여행 기간을 기준으로 알려 줌
    days = trip_days(trip)
    closed = closed_days(current.get("open_days"), days, current.get("open_dates"))
    if closed:
        detail["closed_days"] = closed
        if status == "유효" and len(closed) == len(days):
            status = "변경"
            detail["reason"] = "여행 기간에는 쉬는 날이라 갈 수 없어요."
        elif status == "유효":
            note = f"여행 중 {short_days(closed, days)}{_eun(closed[-1])} 쉬어요."
            detail["reason"] = f"{detail.get('reason') or '지금 영업 중이에요.'} {note}"
    # 영업시간이 바뀐 것만으로는 못 가는 게 아니라서 판정은 그대로 두고 안내만 붙임 (여행 날 문을 여는지는 위에서 따로 봄)
    if status == "유효" and saved.get("hours") and current.get("hours") and saved["hours"] != current["hours"]:
        detail["hours_changed"] = True
        detail["reason"] = f"{detail.get('reason') or '지금 영업 중이에요.'} 영업시간이 저장할 때와 달라졌어요."
    return status, detail


CONFIRMED = "직접 확인"


def keep_confirmed(prev_status: str | None, prev_detail: dict | None, status: str, detail: dict) -> tuple[str, dict]:
    # 사용자가 직접 확인한 곳은 같은 문제가 다시 나오면 그대로 두고, 다른 문제가 새로 생기면 다시 확인 필요로
    if prev_status != CONFIRMED or status not in ("종료", "변경", "확인 불가"):
        return status, detail
    confirmed = (prev_detail or {}).get("confirmed") or {}
    if status != "확인 불가" and detail.get("reason") != confirmed.get("reason"):
        return status, detail
    return CONFIRMED, {**detail, "confirmed": confirmed, "reason": (prev_detail or {}).get("reason")}


def confirm(pin: dict) -> dict:
    detail = pin.get("check_detail") or {}
    at = date.today()
    new = {**detail, "confirmed": {"status": pin.get("check_status"), "reason": detail.get("reason"),
                                   "at": at.isoformat()},
           "reason": f"직접 확인했어요 ({at.month}/{at.day}). 이전 안내: {detail.get('reason') or pin.get('check_status')}"}
    db.set_check(pin["id"], CONFIRMED, new)
    return new


def _check_reason(pin: dict, current: dict, detail: dict, trip: dict | None = None) -> str:
    try:
        v = verify.verify_reason(pin, current.get("website"), trip)
    except Exception as e:
        v = {"verdict": "모름", "summary": "홈페이지를 확인하지 못했어요.", "error": str(e)[:100]}
    if not v:
        return "유효"
    detail["reason_check"] = v
    verdict = v.get("verdict")
    if verdict in VERDICT_MAP:
        if v.get("source"):
            detail["source"] = v["source"]
        todo = (pin.get("todo") or "").strip()
        if verdict == "가능":
            # 할 일까지 확인된 곳만 "무엇도 할 수 있다"고 알려 줌. 근거 문장은 reason_check에 남김
            detail["reason"] = f"지금 영업 중이고, '{todo}'도 할 수 있어요." if todo else v.get("summary")
            # 여행 기간 중 하루만 안 되는 경우는 정기 휴무처럼 갈 수 있음으로 두고 그날만 알려 줌
            if v.get("some_days"):
                detail["reason"] = f"{detail['reason']} {verify.korean_summary(v['some_days'])}"
        else:
            detail["reason"] = v.get("summary")
        return VERDICT_MAP[verdict]
    # 이유까지는 확인 못 한 곳은 영업 중이라는 것만 알려 줌
    detail["reason"] = "지금 영업 중이에요."
    return "유효"


def check_map(map_id: str) -> list[dict]:
    pins = db.list_pins(map_id)
    trip = db.get_map(map_id)
    # 장소마다 홈페이지와 LLM을 거쳐서 몇 곳씩 동시에 확인
    with ThreadPoolExecutor(max_workers=4) as ex:
        checked = list(ex.map(lambda p: check_pin(p, trip), pins))
    results = []
    for pin, (status, detail) in zip(pins, checked):
        status, detail = keep_confirmed(pin.get("check_status"), pin.get("check_detail"), status, detail)
        db.set_check(pin["id"], status, detail)
        results.append({"pin_id": pin["id"], "name": pin["name"], "status": status, **detail})
    return results
