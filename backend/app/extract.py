import json
import re
from functools import lru_cache

from . import config

PROMPT = """너는 여행 영상에서 사람들이 "가고 싶은 곳"을 정리해 주는 도우미다.
아래는 SNS 여행 영상의 제목, 설명/캡션, 자막이다. 자막은 자동 생성이라 오타가 많다
(예: "타큐슈"는 "기타큐슈", "천주공항"은 "청주공항", "약기카레"는 "야키카레").
오타는 문맥으로 바로잡되, 지명·가게·메뉴 이름만 고쳐라.
평가하는 말(맛있다/맛없다, 쏘쏘, 별로, 비싸다 등)은 고치지 말고 들리고 보이는 그대로 옮겨라.
"개맛없음"을 "게맛있음"으로 바꾸는 것처럼 뜻이 뒤집히면 안 된다.
{video_rule}
{task}
{{
  "places": [
    {{
      "name": "한국어 가게/장소 이름. 영상에 이름이 없으면 null",
      "name_local": "현지 표기(일본어 등). 모르면 null",
      "area": "지역 (예: 기타큐슈 고쿠라역 근처)",
      "city": "도시 이름만 (예: 도쿄, 기타큐슈). 모르면 null",
      "town": "동네나 역 이름만 짧게 (예: 신주쿠, 고쿠라역). 모르면 null",
      "address": "주소가 나오면 그대로, 없으면 null. 링크는 넣지 마라",
      "map_url": "설명란에 이 가게의 지도 링크(maps.app.goo.gl 등)가 있으면 그대로, 없으면 null",
      "category": "food | cafe | bar | exhibition | popup | shop | sight | lodging | transport | other",
      "reasons": ["가고 싶은 이유. 거기서 무엇을 하고 왜 좋은지를 영상 속 말 그대로 한 문장으로"],
      "todo": "거기서 할 일 한 가지를 '~하기'로 짧게 (예: 유자 시오라멘 먹기, 해 질 녘 항구 야경 보기). 15자 안쪽",
      "period": "기간 한정 정보가 있으면 (예: 11월까지), 없으면 null",
      "time_sec": 영상에서 이 장소가 처음 나오는 시간(초, 자막의 [분:초] 기준). 모르면 null,
      "evidence": "근거가 된 자막/캡션 문장 그대로"
    }}
  ]
}}

규칙:
- 이름을 찾지 못하고 "고쿠라역 이자카야"처럼 종류와 위치만 있으면 name은 null로 두고 area와 reasons를 채워라.
- 이유는 영상 속 평가에서 뽑아라. 지어내지 마라.
- 영상에서 별로라거나 보통이라고 한 곳도 넣되, reasons에 그 평가를 그대로 적어라. 좋게 바꾸지 마라.
  예: "유명하지만 맛은 별로라고 함", "그냥 쏘쏘했다고 함"
- 이유를 "구경", "인생샷", "정식 먹고"처럼 한 단어로 끝내지 마라. 영상에서 말한 대상과 평가를 붙여라.
  나쁜 예: "정식 먹고" / 좋은 예: "아침 정식이 싸고 든든하다고 함"
  나쁜 예: "야키니쿠" / 좋은 예: "두툼한 소혀 구이가 맛있다고 함"
- 메뉴 이름, 가격, 운영 기간, 한정 판매처럼 나중에 확인할 수 있는 정보가 영상에 있으면 이유에 꼭 넣어라.
- todo는 reasons에서 가장 중요한 하나를 메뉴나 대상 이름이 들어가게 줄여라. "맛집 가기", "구경하기"처럼 흐리게 쓰지 마라.
  가게 이름은 따로 보이니 todo에 넣지 마라. 나쁜 예: "요시노야에서 정식 먹기" / 좋은 예: "싸고 든든한 아침 정식 먹기"
- 한 영상에 장소가 여러 개면 모두 넣어라.

=== 영상 ===
{video_text}
"""

TASK_ALL = "영상에 나온 장소를 모두 찾아 JSON 하나로만 답하라. 형식:"

TASK_MISSED = """아래 장소는 이미 찾았다.
{found}
영상과 자막을 처음부터 끝까지 다시 보고, 이 목록에 없는 장소만 찾아 JSON 하나로만 답하라.
먹은 음식, 마신 술, 들른 가게, 구경한 곳은 가게 이름을 몰라도 각각 하나의 장소로 넣어라.
한 문장에 장소가 둘이면 (예: "라멘 먹고 타워에서 야경 보기") 따로 나눠라.
더 없으면 places를 빈 목록으로 답하라. 형식:"""

VIDEO_RULE = """
영상도 함께 주어진다. 가게 이름이 말로는 안 나와도 화면 자막이나 간판에 나오면 그 이름으로 name과
name_local을 채우고, evidence 앞에 "화면:"을 붙여 화면에서 읽은 글자를 적어라.
"""


BUSY_CODES = {429, 500, 503, 504}
last_model = None


@lru_cache(maxsize=1)
def _client():
    # 매번 새로 만들면 요청 도중에 연결이 닫혀서 하나를 계속 사용
    # 재시도를 길게 하면 붐빌 때 몇 분씩 기다려서, 한 번만 다시 해 보고 다른 모델로 넘어감
    from google import genai
    from google.genai import types

    if not config.GEMINI_API_KEY:
        raise RuntimeError("GEMINI_API_KEY가 없습니다. backend/.env에 넣어 주세요.")
    retry = types.HttpRetryOptions(attempts=2, initial_delay=1, max_delay=4)
    return genai.Client(api_key=config.GEMINI_API_KEY,
                        http_options=types.HttpOptions(retry_options=retry, timeout=120_000))


def _generate(contents, cfg):
    global last_model
    from google.genai import errors

    err = None
    for model in [config.GEMINI_MODEL, *config.GEMINI_FALLBACKS]:
        try:
            resp = _client().models.generate_content(model=model, contents=contents, config=cfg)
            last_model = model
            return resp
        except errors.APIError as e:
            if e.code not in BUSY_CODES:
                raise
            err = e
    raise err


def parse_places_json(text: str) -> list[dict]:
    # 응답 앞뒤에 ```json 이 붙어 오는 경우가 있어서 중괄호 사이만 사용
    t = text.strip()
    t = t[t.find("{"): t.rfind("}") + 1]
    try:
        data = json.loads(t)
    except json.JSONDecodeError:
        # 가벼운 모델이 마지막 항목 뒤에 쉼표를 남기는 경우가 있어서 지우고 다시 읽음
        data = json.loads(re.sub(r",\s*([}\]])", r"\1", t))
    return [p for p in data.get("places", []) if isinstance(p, dict)]


def extract_places(video_text: str, youtube_id: str | None = None) -> list[dict]:
    return _ask_places(TASK_ALL, video_text, youtube_id)


def find_missed(video_text: str, found: list[dict], youtube_id: str | None = None) -> list[dict]:
    # 한 번에 다 찾으라고 하면 몇 곳씩 빠져서, 찾은 목록을 보여 주고 빠진 곳만 다시 물어봄
    lines = []
    for c in found:
        t = c.get("time_sec")
        when = f"{t // 60}:{t % 60:02d}" if isinstance(t, int) else "시간 모름"
        lines.append(f"- {c.get('name') or c.get('area') or '이름 없음'} ({when}): {', '.join(c.get('reasons') or [])}")
    task = TASK_MISSED.format(found="\n".join(lines) or "(없음)")
    return _ask_places(task, video_text, youtube_id)


def _ask_places(task: str, video_text: str, youtube_id: str | None) -> list[dict]:
    from google.genai import types

    prompt = PROMPT.format(task=task, video_text=video_text, video_rule=VIDEO_RULE if youtube_id else "")
    parts = [types.Part(text=prompt)]
    if youtube_id:
        url = f"https://www.youtube.com/watch?v={youtube_id}"
        parts.insert(0, types.Part(file_data=types.FileData(file_uri=url)))

    cfg = types.GenerateContentConfig(
        response_mime_type="application/json",
        temperature=0.2,
        thinking_config=types.ThinkingConfig(thinking_level=config.GEMINI_THINKING),
    )
    resp = _generate(types.Content(parts=parts), cfg)
    try:
        return parse_places_json(resp.text)
    except json.JSONDecodeError:
        # 그래도 JSON이 깨져 있으면 한 번만 다시 물어봄
        return parse_places_json(_generate(types.Content(parts=parts), cfg).text)


NAME_PROMPT = """이 영상 구간은 여행 영상의 일부다. 이 장면에 나오는 가게는 "{hint}"(으)로 소개됐다.
화면 자막이나 간판, 메뉴판에 보이는 가게 이름을 찾아 JSON 하나로만 답하라.
{{"name": "한국어 이름 또는 null", "name_local": "현지 표기 또는 null", "evidence": "화면에서 읽은 글자 그대로 또는 null"}}
보이지 않으면 지어내지 말고 name을 null로 둬라."""


def name_from_scene(youtube_id: str, time_sec: int, hint: str) -> dict:
    # 이름이 없는 후보만 그 시간 앞뒤 장면을 잘라서 다시 확인
    from google.genai import types

    clip = types.VideoMetadata(start_offset=f"{max(time_sec - 4, 0)}s", end_offset=f"{time_sec + 8}s")
    video = types.Part(file_data=types.FileData(file_uri=f"https://www.youtube.com/watch?v={youtube_id}"),
                       video_metadata=clip)
    cfg = types.GenerateContentConfig(
        response_mime_type="application/json",
        temperature=0,
        thinking_config=types.ThinkingConfig(thinking_level=config.GEMINI_THINKING),
    )
    resp = _generate(types.Content(parts=[video, types.Part(text=NAME_PROMPT.format(hint=hint))]), cfg)
    t = resp.text.strip()
    return json.loads(t[t.find("{"): t.rfind("}") + 1])
