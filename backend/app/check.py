from concurrent.futures import ThreadPoolExecutor

from . import db, places, verify

# 폐업은 종료, 임시 휴업은 변경
STATUS_MAP = {
    "OPERATIONAL": "유효",
    "CLOSED_PERMANENTLY": "종료",
    "CLOSED_TEMPORARILY": "변경",
}
# 영업 중이어도 가고 싶은 이유(메뉴, 기간 한정)가 끝났으면 종료로 봄
VERDICT_MAP = {"가능": "유효", "끝남": "종료", "바뀜": "변경"}


def check_pin(pin: dict) -> tuple[str, dict]:
    saved = pin.get("place") or {}
    try:
        if saved.get("place_id"):
            current = places.get_place(saved["place_id"])
        else:
            current = places.search_place(places.build_query(pin))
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
    hours_changed = saved.get("opening_hours") and current.get("opening_hours") \
        and saved["opening_hours"] != current["opening_hours"]
    if status == "유효" and hours_changed:
        status = "변경"
        detail["reason"] = "저장할 때와 영업시간이 달라졌어요."
    if status == "유효":
        status = _check_reason(pin, current, detail)
    return status, detail


def _check_reason(pin: dict, current: dict, detail: dict) -> str:
    try:
        v = verify.verify_reason(pin, current.get("website"))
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
        else:
            detail["reason"] = v.get("summary")
        return VERDICT_MAP[verdict]
    # 이유까지는 확인 못 한 곳은 영업 중이라는 것만 알려 줌
    detail["reason"] = "지금 영업 중이에요."
    return "유효"


def check_map(map_id: str) -> list[dict]:
    pins = db.list_pins(map_id)
    # 장소마다 홈페이지와 LLM을 거쳐서 몇 곳씩 동시에 확인
    with ThreadPoolExecutor(max_workers=4) as ex:
        checked = list(ex.map(check_pin, pins))
    results = []
    for pin, (status, detail) in zip(pins, checked):
        db.set_check(pin["id"], status, detail)
        results.append({"pin_id": pin["id"], "name": pin["name"], "status": status, **detail})
    return results
