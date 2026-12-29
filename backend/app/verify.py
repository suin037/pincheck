import json
import re
from datetime import date

import requests
from bs4 import BeautifulSoup

from . import extract

PAGE_LIMIT = 6000
# 기본 요청 헤더로 보내면 막는 사이트가 있어서 브라우저처럼 보냄
HEADERS = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) PinCheck/1.0"}

PROMPT = """너는 여행자가 저장해 둔 장소의 "가고 싶은 이유"가 오늘도 가능한지 확인한다.
오늘: {today}
여행 기간: {trip}
장소: {name} ({area})
저장한 날: {saved}
거기서 할 일: {todo}
가고 싶은 이유: {reasons}
기간 정보: {period}

{source_rule}

JSON 하나로만 답하라.
{{"verdict": "가능 | 끝남 | 바뀜 | 모름", "quote": "근거가 된 원문 그대로. 없으면 null", "summary": "여행자에게 말하듯 한국어 해요체 한 문장", "some_days": "여행 기간 중 일부 날짜에만 할 수 없으면 그 조건을 짧은 해요체 한 문장으로(예: 주말과 공휴일에는 안 팔아요. / 12/12(토)은 예약 손님만 받아요.), 아니면 null"}}

규칙:
- 할 일과 이유에 나온 메뉴, 전시, 행사, 상품이 지금도 있다고 나오면 가능.
- 기간이 지났거나 판매, 운영이 끝났다고 나오면 끝남.
- 가격, 운영 시간, 장소, 내용이 바뀌었다고 나오면 바뀜.
- 이유와 관련된 내용을 찾지 못하면 모름. 추측하지 마라.
- 할 일 뒤에 (여행자가 직접 고침)이 붙어 있으면, 가고 싶은 이유(영상에서 나온 말)보다 할 일을 기준으로 확인한다.
- 여행 기간 중 일부 날짜에만 할 수 없고 다른 날은 할 수 있으면 가능으로 하고, 그날은 some_days에 적는다. 여행 기간 내내 할 수 없을 때만 끝남이나 바뀜으로 한다.
- some_days에는 할 수 없는 날만 쓴다. 여행 기간 날짜를 하나씩 늘어놓지 마라. 요일이나 조건으로 말할 수 있으면 날짜 대신 조건을 쓴다(예: "평일에만 팔아요.", "주말에는 안 팔아요."). 날짜를 써야 하면 두 개까지만 쓰고, 이어지는 날은 "12/31(목)~1/3(일)"처럼 줄인다. "~ㄹ 수 없을 수 있어요"처럼 흐리지 말고 확인한 내용만 쓴다.
- 오늘 문을 여는지, 정기 휴무 요일은 따지지 마라. 그건 따로 확인한다. 메뉴, 행사, 기간이 여행 기간에도 유효한지만 본다.

summary 쓰는 법:
- 40자 안팎의 한 문장, "~요."로 끝나는 해요체로 쓴다.
- 어디서 무엇을 봤는지만 쓴다. "판단했다", "판단했습니다", "것으로 보인다" 같은 말은 쓰지 않는다.
- 오늘 날짜나 요일은 쓰지 않는다. 일본어 글자도 쓰지 않는다.
- 예: "홈페이지에 튀김덮밥 메뉴가 그대로 있어요." "공식 SNS에 가을 한정 메뉴가 11월에 끝났다고 나와요."
"""

PAGE_RULE = "아래는 이 가게 홈페이지의 글이다. 이 글만 보고 판단하라.\n=== 홈페이지 ===\n{text}"
SEARCH_RULE = "이 가게의 공식 홈페이지, 공식 SNS, 예약 사이트를 검색해서 최근 정보로 판단하라."


def page_text(url: str) -> str:
    r = requests.get(url, headers=HEADERS, timeout=10)
    r.raise_for_status()
    r.encoding = r.apparent_encoding  # 일본 사이트는 Shift_JIS가 많아서 인코딩을 다시 맞춤
    soup = BeautifulSoup(r.text, "html.parser")
    for tag in soup(["script", "style", "noscript"]):
        tag.decompose()
    return " ".join(soup.get_text(" ").split())[:PAGE_LIMIT]


def _trip_text(trip: dict | None) -> str:
    if not trip or not trip.get("depart_on"):
        return "모름"
    return f"{trip['depart_on']} ~ {trip.get('return_on') or trip['depart_on']}"


def _ask(pin: dict, source_rule: str, search: bool, trip: dict | None = None) -> dict:
    from google.genai import types

    prompt = PROMPT.format(
        # 휴무일 판단이 틀리지 않게 요일까지 넣음
        today=f"{date.today().isoformat()} ({'월화수목금토일'[date.today().weekday()]}요일)",
        name=pin.get("name"),
        area=pin.get("area") or "",
        saved=(pin.get("created_at") or "")[:10],
        todo=(pin.get("todo") or "따로 없음") + (" (여행자가 직접 고침)" if pin.get("todo_by_user") else ""),
        reasons=", ".join(pin.get("reasons") or []),
        period=pin.get("period") or "없음",
        source_rule=source_rule,
        trip=_trip_text(trip),
    )
    if search:
        # 검색 도구를 쓸 때는 JSON 모드를 같이 못 쓰는 모델이 있어서 글로 받아서 꺼냄
        cfg = types.GenerateContentConfig(temperature=0, tools=[types.Tool(google_search=types.GoogleSearch())])
    else:
        cfg = types.GenerateContentConfig(temperature=0, response_mime_type="application/json")
    resp = extract._generate(prompt, cfg)
    t = resp.text or ""
    result = json.loads(t[t.find("{"): t.rfind("}") + 1])
    if search:
        result["source"] = _first_source(resp)
    result["summary"] = korean_summary(result.get("summary"))
    return result


JAPANESE = re.compile(r"[\u3040-\u30ff\u4e00-\u9fff]")
REWRITE_PROMPT = "다음 문장을 뜻은 그대로 두고 한국어로만 다시 써라. 일본어 글자는 한국어로 옮겨라. 문장만 답하라.\n{text}"


def korean_summary(text: str | None) -> str | None:
    # 프롬프트로 한국어만 쓰라고 해도 원문 일본어를 섞을 때가 있어서 한 번 더 고침
    if not text or not JAPANESE.search(text):
        return text
    try:
        from google.genai import types

        resp = extract._generate(REWRITE_PROMPT.format(text=text), types.GenerateContentConfig(temperature=0))
        return (resp.text or "").strip() or text
    except Exception:
        return text


def _first_source(resp) -> str | None:
    try:
        chunks = resp.candidates[0].grounding_metadata.grounding_chunks or []
        return next((c.web.uri for c in chunks if c.web and c.web.uri), None)
    except (AttributeError, IndexError, TypeError):
        return None


def verify_reason(pin: dict, website: str | None, trip: dict | None = None) -> dict | None:
    if not pin.get("reasons") and not pin.get("todo"):
        return None
    # 제출한 구조대로 홈페이지 글을 먼저 보고, 홈페이지가 없거나 답을 못 찾을 때만 검색
    if website:
        try:
            text = page_text(website)
            if len(text) >= 200:
                result = _ask(pin, PAGE_RULE.format(text=text), search=False, trip=trip)
                if result.get("verdict") != "모름":
                    return {**result, "source": website, "method": "홈페이지"}
        except Exception:
            pass
    result = _ask(pin, SEARCH_RULE, search=True, trip=trip)
    return {**result, "method": "검색"}
