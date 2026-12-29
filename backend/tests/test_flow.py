from datetime import date
# 외부 API 없이 전체 흐름 확인 (유튜브, Gemini, Places는 가짜 응답)
# 자막은 기타큐슈 쇼츠(3aC9jRjOZSk)에서 실제로 받은 일부
import os
import tempfile

os.environ["PINCHECK_DB"] = os.path.join(tempfile.mkdtemp(), "test.db")

from fastapi.testclient import TestClient  # noqa: E402

from app import check, db, extract, main, places, sources, verify  # noqa: E402

FAKE_VIDEO = sources.VideoText(
    url="https://www.youtube.com/shorts/3aC9jRjOZSk",
    platform="youtube",
    video_id="3aC9jRjOZSk",
    title="내가 여기를 세번이나 간 이유",
    segments=[
        sources.Segment(24.0, "70분 만에 기타 큐슈 도착 일단 첫기는 스시로 가성비 미쳤고요."),
        sources.Segment(47.0, "도착하자마자 약기카레 먹고 전기"),
        sources.Segment(60.0, "저녁에는 고쿠라역 이작카야에서 맥주"),
        sources.Segment(3.0, "천주공항까지 60분으로 정말 빨리"),
    ],
)

FAKE_LLM = """```json
{"places": [
 {"name": "스시로", "name_local": "スシロー", "area": "기타큐슈", "address": null, "category": "food",
  "reasons": ["가성비 좋은 회전초밥"], "period": null, "time_sec": 24, "evidence": "첫기는 스시로 가성비 미쳤고요"},
 {"name": null, "name_local": null, "area": "기타큐슈 고쿠라역 근처", "address": null, "category": "bar",
  "reasons": ["맥주 한잔"], "period": null, "time_sec": 60, "evidence": "고쿠라역 이작카야에서 맥주"},
 {"name": "청주국제공항", "name_local": null, "area": "청주", "address": null, "category": "transport",
  "reasons": ["출국 공항"], "period": null, "time_sec": 3, "evidence": "천주공항까지 60분"}
]}
```"""


def fake_search(query):
    if "スシロー" in query:
        return {"place_id": "p1", "display_name": "스시로 고쿠라점", "address": "기타큐슈",
                "lat": 33.88, "lng": 130.88, "business_status": "OPERATIONAL",
                "maps_url": "https://maps.google.com/?cid=1", "website": None,
                "opening_hours": ["월: 11:00~22:00"]}
    if "고쿠라" in query:
        return {"place_id": "p2", "display_name": "고쿠라 이자카야", "address": "고쿠라",
                "lat": 33.88, "lng": 130.87, "business_status": "CLOSED_TEMPORARILY",
                "maps_url": "https://maps.google.com/?cid=2", "website": None, "opening_hours": None}
    return None


def fake_get_place(place_id):
    return {"p1": fake_search("スシロー"), "p2": fake_search("고쿠라")}.get(place_id)


def test_prompt_text_has_timestamps():
    t = FAKE_VIDEO.as_prompt_text()
    assert "[00:24]" in t and "[01:00]" in t


def test_clean_url():
    assert sources.clean_url("https://www.youtube.com/shorts/OZ0XIB2_9PI?si=yUV3") == \
        "https://www.youtube.com/shorts/OZ0XIB2_9PI"
    assert sources.clean_url("https://www.instagram.com/reel/DZxFL22OBEz/?jplx=YXJr") == \
        "https://www.instagram.com/reel/DZxFL22OBEz/"
    assert "v=abc" in sources.clean_url("https://www.youtube.com/watch?v=abc")


def test_query_without_name_uses_reason():
    c = {"name": None, "area": "모지코", "reasons": ["야키카레"], "category": "food"}
    assert places.build_query(c) == "모지코 야키카레 맛집"
    c = {"name": "스시로", "name_local": "スシロー", "area": "기타큐슈"}
    assert places.build_query(c) == "スシロー 기타큐슈"


def test_parse_llm_json_with_trailing_comma():
    text = '{"places": [{"name": "스시로", "reasons": ["가성비"],}, ]}'
    assert extract.parse_places_json(text)[0]["name"] == "스시로"


def test_parse_llm_json_with_code_fence():
    ps = extract.parse_places_json(FAKE_LLM)
    assert len(ps) == 3 and ps[1]["name"] is None


def test_full_flow(monkeypatch):
    monkeypatch.setattr(sources, "fetch_video_text", lambda url: FAKE_VIDEO)
    monkeypatch.setattr(extract, "extract_places", lambda text, youtube_id=None: extract.parse_places_json(FAKE_LLM))
    # 다시 찾기에서 이미 있는 스시로가 또 나와도 하나로 합쳐져야 함
    monkeypatch.setattr(extract, "find_missed", lambda text, found, youtube_id=None: [{"name": "스시로 고쿠라점"}])
    monkeypatch.setattr(places, "search_place", fake_search)
    monkeypatch.setattr(places, "get_place", fake_get_place)
    monkeypatch.setattr(verify, "verify_reason", lambda pin, website, trip=None: None)

    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "기타큐슈 같이 가자"}).json()

    job = c.post(f"/maps/{m['id']}/analyze", json={"url": FAKE_VIDEO.url}).json()
    j = c.get(f"/jobs/{job['id']}").json()
    assert j["status"] == "done", j
    cands = j["candidates"]
    assert [x["default_selected"] for x in cands] == [True, True, False]
    assert cands[1]["needs_name_check"] is True
    assert cands[1]["place_is_guess"] is True and cands[0]["place_is_guess"] is False

    chosen = [x["cid"] for x in cands if x["default_selected"]]
    saved = c.post(f"/maps/{m['id']}/pins", json={"job_id": job["id"], "cids": chosen}).json()
    assert len(saved) == 2 and saved[0]["reasons"] == ["가성비 좋은 회전초밥"]

    pins = c.get(f"/maps/{m['id']}/pins").json()
    assert len(pins) == 2

    # 친구가 같은 링크에서 같은 곳을 저장하면 핀은 그대로, 저장한 사람만 늘어남
    c.post(f"/maps/{m['id']}/pins", json={"job_id": job["id"], "cids": chosen[:1], "by": "지민"})
    c.post(f"/maps/{m['id']}/pins", json={"job_id": job["id"], "cids": chosen[:1], "by": "수인"})
    pins = c.get(f"/maps/{m['id']}/pins").json()
    assert len(pins) == 2
    assert pins[0]["saved_by"] == "지민, 수인"

    # 기기 id로 저장하면 나중에 이름을 바꿔도 지도에 새 이름이 보임
    c.post(f"/maps/{m['id']}/pins", json={"job_id": job["id"], "cids": chosen[1:2], "by": "친구", "by_id": "a1b2c3d4"})
    c.put(f"/maps/{m['id']}/members/a1b2c3d4", json={"name": "하늘"})
    pins = c.get(f"/maps/{m['id']}/pins").json()
    assert pins[1]["saved_by"] == "하늘"

    result = c.post(f"/maps/{m['id']}/check").json()
    assert {r["status"] for r in result} == {"유효", "변경"}

    # 같은 영상을 다른 지도에서 다시 넣으면 분석 없이 바로 결과가 나옴
    monkeypatch.setattr(sources, "fetch_video_text", lambda url: (_ for _ in ()).throw(AssertionError("다시 분석함")))
    m2 = c.post("/maps", json={"name": "다른 지도"}).json()
    again = c.post(f"/maps/{m2['id']}/analyze", json={"url": FAKE_VIDEO.url}).json()
    assert again["status"] == "done" and len(again["candidates"]) == len(cands)


def test_busy_model_falls_back(monkeypatch):
    from google.genai import errors

    tried = []

    class FakeModels:
        def generate_content(self, model, contents, config):
            tried.append(model)
            if model == "busy":
                raise errors.ServerError(503, {"error": {"code": 503, "message": "busy", "status": "UNAVAILABLE"}}, None)
            return type("R", (), {"text": FAKE_LLM})()

    monkeypatch.setattr(extract.config, "GEMINI_MODEL", "busy")
    monkeypatch.setattr(extract.config, "GEMINI_FALLBACKS", ["ok"])
    monkeypatch.setattr(extract, "_client", lambda: type("C", (), {"models": FakeModels()})())
    assert len(extract.extract_places("텍스트")) == 3
    assert tried == ["busy", "ok"] and extract.last_model == "ok"


def test_fix_times_uses_transcript():
    raw = [{"evidence": "저녁에는 고쿠라역 이작카야에서 맥주", "time_sec": 100}]
    from app import pipeline
    pipeline.fix_times(raw, FAKE_VIDEO.segments)
    assert raw[0]["time_sec"] == 60


def test_fill_names_from_scene(monkeypatch):
    from app import pipeline
    raw = [{"name": None, "area": "고쿠라역 근처", "reasons": ["맥주"], "time_sec": 60},
           {"name": "스시로", "time_sec": 24}]
    asked = []

    def fake_scene(yid, t, hint):
        asked.append(t)
        return {"name": "뉴로바타 카타나쇼쿠도", "name_local": "ニューロバタ カタナ食堂", "evidence": "뉴로바타 카타나쇼쿠도"}

    monkeypatch.setattr(extract, "name_from_scene", fake_scene)
    pipeline.fill_names(raw, "3aC9jRjOZSk")
    assert asked == [60]
    assert raw[0]["name"] == "뉴로바타 카타나쇼쿠도" and raw[0]["evidence"].startswith("화면:")


def test_generic_names_are_cleared():
    from app import pipeline
    raw = [{"name": "고쿠라역 이자카야", "area": None, "time_sec": 60},
           {"name": "모지코 카페", "area": "기타큐슈 모지코"},
           {"name": "야키니쿠 아지 이치방 쇼짱", "area": "고쿠라"},
           {"name": "스시로", "area": "고쿠라역 근처"}]
    pipeline.clear_generic_names(raw)
    assert raw[0]["name"] is None and raw[0]["area"] == "고쿠라역 이자카야"
    assert raw[1]["name"] is None
    assert raw[2]["name"] == "야키니쿠 아지 이치방 쇼짱"
    assert raw[3]["name"] == "스시로"


def test_merge_missed_keeps_new_places():
    from app import pipeline
    raw = [{"name": "모지코역", "time_sec": 58, "reasons": ["인생샷"]},
           {"name": None, "time_sec": 60, "reasons": ["맥주 한잔"]}]
    extra = [{"name": None, "time_sec": 58, "reasons": ["야키카레"]},
             {"name": None, "time_sec": 61, "reasons": ["맥주 한잔 하기 좋음"]},
             {"name": "모지코 역", "time_sec": 58}]
    merged = pipeline.merge_missed(raw, extra)
    assert len(merged) == 3 and merged[2]["reasons"] == ["야키카레"]


def test_region_is_not_selected_by_default(monkeypatch):
    from app import pipeline
    city = {"place_id": "c1", "display_name": "시모노세키시", "business_status": None}
    monkeypatch.setattr(places, "search_place", lambda q: city if "시모노세키" in q else fake_search(q))
    cands = pipeline.build_candidates([
        {"name": "시모노세키", "category": "sight", "reasons": ["자전거길"]},
        {"name": "스시로", "name_local": "スシロー", "category": "food"},
    ])
    assert [c["default_selected"] for c in cands] == [False, True]


OPEN_SHOP = {"place_id": "p9", "display_name": "카레혼포", "business_status": "OPERATIONAL",
             "website": "https://example.com", "maps_url": "https://maps.google.com/?cid=9", "opening_hours": None}
PIN = {"id": "x", "name": "카레혼포", "reasons": ["가을 한정 몽블랑"], "place": {"place_id": "p9"}}


def test_reason_ended_turns_open_shop_into_closed(monkeypatch):
    monkeypatch.setattr(places, "get_place", lambda pid: OPEN_SHOP)
    monkeypatch.setattr(verify, "page_text", lambda url: "가을 한정 몽블랑 판매는 11월 30일로 종료했습니다. " * 10)
    monkeypatch.setattr(verify, "_ask", lambda pin, rule, search, trip=None: {
        "verdict": "끝남", "summary": "가을 한정 몽블랑 판매가 11월 30일에 끝났다", "quote": "11월 30일로 종료"})
    status, detail = check.check_pin(PIN)
    assert status == "종료"
    assert detail["reason"].startswith("가을 한정 몽블랑")
    assert detail["source"] == "https://example.com" and detail["reason_check"]["method"] == "홈페이지"


def test_reason_falls_back_to_search_without_page(monkeypatch):
    asked = []

    def fake_ask(pin, rule, search, trip=None):
        asked.append(search)
        return {"verdict": "가능", "summary": "공식 SNS에 지금도 판매 중이라고 나온다", "source": "https://x.com/shop"}

    monkeypatch.setattr(places, "get_place", lambda pid: {**OPEN_SHOP, "website": None})
    monkeypatch.setattr(verify, "_ask", fake_ask)
    status, detail = check.check_pin(PIN)
    assert asked == [True]
    assert status == "유효" and detail["source"] == "https://x.com/shop"


def test_summary_with_japanese_is_rewritten(monkeypatch):
    monkeypatch.setattr(extract, "_generate", lambda contents, cfg: type("R", (), {"text": "추천 메뉴에 야키카레가 있다"})())
    assert verify.korean_summary("お勧めメニュー에 焼きカレー가 있다") == "추천 메뉴에 야키카레가 있다"
    assert verify.korean_summary("이미 한국어 문장") == "이미 한국어 문장"


def test_youtube_continues_when_ytdlp_is_blocked(monkeypatch):
    def blocked(url):
        raise RuntimeError("Sign in to confirm you're not a bot")
    monkeypatch.setattr(sources, "_ytdlp_info", blocked)
    monkeypatch.setattr(sources, "_youtube_transcript", lambda vid: [])
    vt = sources.fetch_video_text("https://www.youtube.com/shorts/3aC9jRjOZSk")
    assert vt.video_id == "3aC9jRjOZSk" and vt.segments == []


def test_busy_error_is_friendly():
    from app import pipeline
    assert "다시 해 주세요" in pipeline.friendly_error(RuntimeError("503 UNAVAILABLE"))


def test_maps_link_is_not_used_as_address_and_is_followed(monkeypatch):
    from app import pipeline
    c = {"name": "akim'p", "area": "도쿄", "address": "https://maps.app.goo.gl/uPFmsY7c1YMmjv9eA"}
    assert places.build_query(c) == "akim'p 도쿄"

    calls = []
    monkeypatch.setattr(places, "resolve_maps_link",
                        lambda url: {"name": "akim'p", "lat": 35.71, "lng": 139.81})
    monkeypatch.setattr(places, "search_place",
                        lambda q, near=None: calls.append((q, near)) or {"place_id": "a1", "business_status": "OPERATIONAL"})
    place, err = pipeline._find(c)
    assert place["place_id"] == "a1" and calls[0] == ("akim'p", (35.71, 139.81))


def test_map_keeps_trip_dates():
    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "일본 여행", "city": "도쿄", "depart_on": "2026-12-18"}).json()
    assert m["depart_on"] == "2026-12-18" and m["return_on"] is None
    c.patch(f"/maps/{m['id']}", json={"return_on": "2026-12-21"})
    got = c.get(f"/maps/{m['id']}").json()
    assert (got["city"], got["depart_on"], got["return_on"]) == ("도쿄", "2026-12-18", "2026-12-21")
    # 핀체크인 날은 비워 두면 하루 전, 사용자가 일주일 전으로 바꿀 수 있음
    assert got["check_on"] is None
    c.patch(f"/maps/{m['id']}", json={"check_on": "2026-12-11"})
    assert c.get(f"/maps/{m['id']}").json()["check_on"] == "2026-12-11"


def test_pin_keeps_todo_and_saver_ids(monkeypatch):
    llm = '{"places": [{"name": "라멘 FeeL", "area": "도쿄 신주쿠", "city": "도쿄", "town": "신주쿠", ' \
          '"category": "food", "reasons": ["유자 향이 확 올라오는 시오라멘"], "todo": "유자 시오라멘 먹기", "time_sec": 12}]}'
    monkeypatch.setattr(sources, "fetch_video_text", lambda url: FAKE_VIDEO)
    monkeypatch.setattr(extract, "extract_places", lambda text, youtube_id=None: extract.parse_places_json(llm))
    monkeypatch.setattr(extract, "find_missed", lambda text, found, youtube_id=None: [])
    monkeypatch.setattr(places, "search_place", lambda q, near=None: None)

    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "도쿄"}).json()
    job = c.post(f"/maps/{m['id']}/analyze", json={"url": FAKE_VIDEO.url + "&v=todo"}).json()
    c.post(f"/maps/{m['id']}/pins", json={"job_id": job["id"], "cids": [0], "by": "지원", "by_id": "f00d"})
    pin = c.get(f"/maps/{m['id']}/pins").json()[0]
    assert pin["todo"] == "유자 시오라멘 먹기"
    assert (pin["city"], pin["town"]) == ("도쿄", "신주쿠")
    assert pin["saved_by"] == "지원" and pin["saved_by_ids"] == ["f00d"]


def test_closed_days_in_trip():
    from datetime import date
    days = check.trip_days({"depart_on": "2026-12-09", "return_on": "2026-12-15"})
    assert len(days) == 7
    # 월요일(구글 기준 1)만 쉬는 가게
    assert check.closed_days([0, 2, 3, 4, 5, 6], days) == ["12/14(월)"]
    assert check.closed_days(None, days) == []
    assert check.trip_days({}) == []
    assert check._eun("12/14(월)") == "은" and check._eun("12/15(화)") == "는"


def test_delete_pin():
    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "지울 지도"}).json()
    pin = db.add_pin(m["id"], {"name": "문 닫은 가게", "reasons": []}, "https://youtu.be/x")
    assert c.delete(f"/maps/{m['id']}/pins/{pin['id']}").json() == {"deleted": True}
    assert c.get(f"/maps/{m['id']}/pins").json() == []
    assert c.delete(f"/maps/{m['id']}/pins/{pin['id']}").status_code == 404


def test_closed_days_special_day():
    # 토요일은 원래 여는 날이지만 이번 주만 특별 휴무
    days = check.trip_days({"depart_on": "2026-12-12", "return_on": "2026-12-15"})
    regular = [0, 1, 3, 4, 5, 6]  # 화요일 정기 휴무
    this_week = ["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-13", "2026-12-14"]
    got = check.closed_days(regular, days, this_week, today=date(2026, 12, 8))
    assert got == ["12/12(토)", "12/15(화)"]
    # 7일이 지난 날짜는 정기 요일로
    later = check.trip_days({"depart_on": "2026-12-19", "return_on": "2026-12-22"})
    assert check.closed_days(regular, later, this_week, today=date(2026, 12, 8)) == ["12/22(화)"]


def test_my_maps_need_login_and_sync(monkeypatch):
    from app import auth

    c = TestClient(main.app)
    assert c.get("/me/maps").status_code == 401

    monkeypatch.setattr(auth, "verify_token", lambda t: {"uid": "u1", "name": "수인"} if t == "ok" else 1 / 0)
    assert c.get("/me/maps", headers={"Authorization": "Bearer bad"}).status_code == 401

    a = c.post("/maps", json={"name": "오사카"}).json()["id"]
    b = c.post("/maps", json={"name": "후쿠오카"}).json()["id"]
    h = {"Authorization": "Bearer ok"}
    got = c.post("/me/maps", json={"map_ids": [a, b, "없는지도"]}, headers=h).json()
    assert {m["id"] for m in got} == {a, b}
    # 같은 지도를 다시 보내도 한 번만 들어감
    assert len(c.post("/me/maps", json={"map_ids": [a]}, headers=h).json()) == 2
    assert c.delete(f"/me/maps/{a}", headers=h).json() == {"deleted": True}
    assert [m["id"] for m in c.get("/me/maps", headers=h).json()] == [b]


def test_kakao_token_from_other_app_is_rejected(monkeypatch):
    from app import auth

    monkeypatch.setattr(auth, "_kakao", lambda path, token: {"app_id": 999})
    r = TestClient(main.app).post("/auth/kakao", json={"access_token": "x"})
    assert r.status_code == 401


def test_kakao_code_needs_known_redirect():
    r = TestClient(main.app).post("/auth/kakao/code", json={"code": "c", "redirect_uri": "https://evil.example"})
    assert r.status_code == 400


def test_delete_me_keeps_friend_pins_without_name(monkeypatch):
    from app import auth, db

    c = TestClient(main.app)
    monkeypatch.setattr(auth, "verify_token", lambda t: {"uid": "u9"})
    monkeypatch.setattr(auth, "delete_account", lambda uid: None)
    h = {"Authorization": "Bearer ok"}
    m = c.post("/maps", json={"name": "도쿄"}).json()["id"]
    c.post("/me/maps", json={"map_ids": [m]}, headers=h)
    c.put(f"/maps/{m}/members/u9", json={"name": "수인"})
    with db.conn() as con:
        con.execute("INSERT INTO pins (id, map_id, name, saved_by) VALUES ('p9', ?, '가게', 'u9, friend')", (m,))
    assert c.delete("/me", headers=h).json() == {"deleted": True}
    assert c.get("/me/maps", headers=h).json() == []
    pin = [p for p in db.list_pins(m) if p["id"] == "p9"][0]
    assert "u9" not in pin["saved_by_ids"] and "탈퇴한 사용자" in pin["saved_by"]


def test_hours_change_is_only_a_note(monkeypatch):
    # 글자 표기만 다르면 아무 안내도 없고, 실제 시간이 바뀌어도 갈 수 있음은 그대로 두고 안내만 붙임
    shop = {**OPEN_SHOP, "website": None, "opening_hours": ["월요일: 오전 11:00~오후 10:00"],
            "hours": ["1 11:00-22:00"]}
    monkeypatch.setattr(places, "get_place", lambda pid: shop)
    monkeypatch.setattr(verify, "verify_reason", lambda pin, site, trip=None: None)
    pin = {**PIN, "place": {"place_id": "p9", "opening_hours": ["월: 11:00~22:00"], "hours": ["1 11:00-22:00"]}}
    status, detail = check.check_pin(pin)
    assert status == "유효" and "hours_changed" not in detail
    pin["place"]["hours"] = ["1 10:00-21:00"]
    status, detail = check.check_pin(pin)
    assert status == "유효" and detail["hours_changed"] and "영업시간이 저장할 때와 달라졌어요" in detail["reason"]


def test_confirmed_pin_stays_until_a_new_problem():
    issue = {"reason": "여행 기간에는 쉬는 날이라 갈 수 없어요."}
    prev = {"reason": "직접 확인했어요", "confirmed": {"status": "변경", "reason": issue["reason"]}}
    # 같은 문제면 직접 확인 유지
    assert check.keep_confirmed("직접 확인", prev, "변경", dict(issue))[0] == "직접 확인"
    # 다른 문제가 새로 생기면 다시 확인 필요
    assert check.keep_confirmed("직접 확인", prev, "종료", {"reason": "폐업"})[0] == "종료"
    # 문제가 풀렸으면 원래 판정
    assert check.keep_confirmed("직접 확인", prev, "유효", {"reason": "영업 중"})[0] == "유효"


def test_confirm_endpoint():
    from app import db

    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "오사카"}).json()["id"]
    with db.conn() as con:
        con.execute("INSERT INTO pins (id, map_id, name, check_status, check_detail) VALUES "
                    "('k1', ?, '쿠쿠루', '변경', '{\"reason\": \"임시 휴업 중이에요.\"}')", (m,))
    r = c.post(f"/maps/{m}/pins/k1/confirm").json()
    assert r["status"] == "직접 확인" and r["confirmed"]["status"] == "변경"
    assert db.get_pin("k1")["check_status"] == "직접 확인"
    assert c.post(f"/maps/{m}/pins/none/confirm").status_code == 404


def test_24_hour_place_is_open_every_day():
    # 이치란 도톤보리점처럼 24시간 영업인 곳을 "일요일만 연다"로 읽어서 쉬는 날로 판정하던 문제
    p = {"regularOpeningHours": {"periods": [{"open": {"day": 0, "hour": 0, "minute": 0}}]},
         "currentOpeningHours": {"periods": [{"open": {"day": 0, "hour": 0, "minute": 0,
                                                        "date": {"year": 2026, "month": 12, "day": 27}}}]}}
    assert places._open_days(p) == list(range(7))
    assert places._open_dates(p) is None
    assert places._hours(p) == ["24시간"]
    from datetime import date
    days = [date(2027, 1, 5), date(2027, 1, 6)]
    assert check.closed_days(places._open_days(p), days, places._open_dates(p), today=date(2027, 1, 4)) == []


def test_open_dates_cover_multi_day_periods():
    # 24시간 영업처럼 여는 시각이 며칠 이어지면, 시작 날짜만이 아니라 그 사이 날짜도 연 날로 봄
    def at(y, m, d, h=0):
        return {"hour": h, "minute": 0, "date": {"year": y, "month": m, "day": d}}

    p = {"currentOpeningHours": {"periods": [{"open": at(2026, 12, 29), "close": at(2027, 1, 5)}]}}
    dates = places._open_dates(p)
    assert dates[0] == "2026-12-29" and "2027-01-04" in dates and "2027-01-05" not in dates
    # 밤 11시에 열어 다음 날 새벽 2시에 닫는 곳은 다음 날도 연 날로 봄
    p = {"currentOpeningHours": {"periods": [{"open": at(2026, 12, 29, 23), "close": at(2026, 12, 30, 2)}]}}
    assert places._open_dates(p) == ["2026-12-29", "2026-12-30"]


def test_same_person_name_shown_once():
    from app import db

    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "오사카"}).json()["id"]
    c.put(f"/maps/{m}/members/dev1", json={"name": "수인"})
    c.put(f"/maps/{m}/members/kakao:1", json={"name": "수인"})
    with db.conn() as con:
        con.execute("INSERT INTO pins (id, map_id, name, saved_by) VALUES ('s1', ?, '이치란', 'dev1, kakao:1')", (m,))
    assert [p["saved_by"] for p in db.list_pins(m) if p["id"] == "s1"] == ["수인"]


def test_edit_todo_rechecks_with_new_todo(monkeypatch):
    from app import db

    asked = []
    monkeypatch.setattr(places, "get_place", lambda pid: {**OPEN_SHOP, "website": None})
    monkeypatch.setattr(verify, "_ask", lambda pin, rule, search, trip=None: asked.append(pin["todo"]) or {
        "verdict": "가능", "summary": "홈페이지에 츠케멘이 있어요."})
    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "오사카"}).json()["id"]
    with db.conn() as con:
        con.execute("INSERT INTO pins (id, map_id, name, reasons, todo, place, check_status) VALUES "
                    "('t1', ?, '이치란', '[\"라멘 맛집\"]', '라멘 먹기', '{\"place_id\": \"p9\"}', '유효')", (m,))
    r = c.patch(f"/maps/{m}/pins/t1", json={"todo": "츠케멘 먹기"}).json()
    assert r["todo"] == "츠케멘 먹기" and r["check_status"] == "유효"
    assert asked == ["츠케멘 먹기"] and db.get_pin("t1")["todo_by_user"] == "1"
    assert "츠케멘 먹기" in r["check_detail"]["reason"]
    assert c.patch(f"/maps/{m}/pins/t1", json={"todo": " "}).status_code == 400


def test_edit_todo_before_checkin_just_saves():
    from app import db

    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "오사카"}).json()["id"]
    with db.conn() as con:
        con.execute("INSERT INTO pins (id, map_id, name, todo) VALUES ('t2', ?, '쿠쿠루', '타코야키 먹기')", (m,))
    r = c.patch(f"/maps/{m}/pins/t2", json={"todo": "네기마요 먹기"}).json()
    assert r["todo"] == "네기마요 먹기" and r["check_status"] is None


def test_closed_days_are_grouped():
    from datetime import date, timedelta

    days = [date(2026, 12, 31) + timedelta(days=i) for i in range(9)]
    labels = check.closed_days(None, days, ["2027-01-05", "2027-01-08"], today=date(2026, 12, 30))
    # 앞으로 7일 안에서 1/5만 여는 날이면 12/31~1/4는 이어지는 쉬는 날로 묶임
    assert check.short_days(labels, days).startswith("12/31(목)~1/4(월)")


def test_places_stop_when_budget_is_spent(monkeypatch):
    from app import budget, config, db

    # 무료 1,000건을 넘은 만큼만 요금: 검색 1,100건이면 100건 × $35/1000 = $3.5
    with db.conn() as c:
        c.execute("DELETE FROM api_usage")
        c.execute("INSERT INTO api_usage VALUES ('2027-01', 'search', 1100), ('2027-01', 'detail', 900), "
                  "('2027-02', 'detail', 1200)")
    assert budget.spent_usd() == 3.5 + 4.0
    monkeypatch.setattr(config, "PLACES_BUDGET_USD", 7.5)
    monkeypatch.setattr(config, "GOOGLE_MAPS_API_KEY", "test")
    try:
        budget.check("detail")
        assert False, "멈춰야 함"
    except budget.BudgetExceeded:
        pass
    # 핀체크인은 확인 불가로, 분석은 시작 전에 503으로 막힘
    status, detail = check.check_pin({**PIN, "place": {"place_id": "p9"}})
    assert status == "확인 불가" and "멈춰" in detail["reason"]
    c = TestClient(main.app)
    m = c.post("/maps", json={"name": "오사카"}).json()["id"]
    assert c.post(f"/maps/{m}/analyze", json={"url": "https://youtu.be/x"}).status_code == 503
    with db.conn() as con:
        con.execute("DELETE FROM api_usage")
