from . import db, places

# 폐업은 종료, 임시 휴업은 변경
# 기간 한정 메뉴·전시 종료는 가게 페이지를 봐야 알 수 있어서 다음 단계에서 추가
STATUS_MAP = {
    "OPERATIONAL": "유효",
    "CLOSED_PERMANENTLY": "종료",
    "CLOSED_TEMPORARILY": "변경",
}


def check_pin(pin: dict) -> tuple[str, dict]:
    saved = pin.get("place") or {}
    try:
        if saved.get("place_id"):
            current = places.get_place(saved["place_id"])
        else:
            current = places.search_place(places.build_query(pin))
    except Exception as e:
        return "확인 불가", {"reason": f"Places 조회 실패: {str(e)[:150]}"}

    if not current:
        return "확인 불가", {"reason": "가게 정보를 찾지 못했다"}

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
        detail["reason"] = "저장할 때와 영업시간이 달라졌다"
    return status, detail


def check_map(map_id: str) -> list[dict]:
    results = []
    for pin in db.list_pins(map_id):
        status, detail = check_pin(pin)
        db.set_check(pin["id"], status, detail)
        results.append({"pin_id": pin["id"], "name": pin["name"], "status": status, **detail})
    return results
