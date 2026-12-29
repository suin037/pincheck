import re
from datetime import date, timedelta
from urllib.parse import parse_qs, unquote_plus, urlparse

import requests

from . import budget, config

SEARCH_URL = "https://places.googleapis.com/v1/places:searchText"
DETAIL_URL = "https://places.googleapis.com/v1/places/{}"
FIELDS = [
    "id",
    "displayName",
    "formattedAddress",
    "shortFormattedAddress",
    "location",
    "businessStatus",
    "googleMapsUri",
    "websiteUri",
    "regularOpeningHours.weekdayDescriptions",
    "regularOpeningHours.periods",
    "currentOpeningHours.periods",
]


def _headers(field_prefix: str = "") -> dict:
    return {
        "Content-Type": "application/json",
        "X-Goog-Api-Key": config.GOOGLE_MAPS_API_KEY,
        "X-Goog-FieldMask": ",".join(field_prefix + f for f in FIELDS),
    }


def _to_result(p: dict) -> dict:
    loc = p.get("location") or {}
    return {
        "place_id": p.get("id"),
        "display_name": (p.get("displayName") or {}).get("text"),
        "address": p.get("formattedAddress"),
        "short_address": p.get("shortFormattedAddress"),
        "lat": loc.get("latitude"),
        "lng": loc.get("longitude"),
        "business_status": p.get("businessStatus"),
        "maps_url": p.get("googleMapsUri"),
        "website": p.get("websiteUri"),
        "opening_hours": (p.get("regularOpeningHours") or {}).get("weekdayDescriptions"),
        "hours": _hours(p),
        "open_days": _open_days(p),
        "open_dates": _open_dates(p),
    }


def _always_open(periods: list[dict] | None) -> bool:
    # 24시간 영업인 곳은 Places가 "일요일 0시에 열고 닫는 시각 없음" 한 줄로 줌
    return bool(periods) and len(periods) == 1 and not periods[0].get("close")


def _hours(p: dict) -> list[str] | None:
    # 요일별 여는·닫는 시각 (예: "1 11:00-22:00"). 글자 표기가 달라도 같은 시간이면 같게 비교하려고 숫자로 둠
    periods = (p.get("regularOpeningHours") or {}).get("periods")
    if not periods:
        return None
    if _always_open(periods):
        return ["24시간"]

    def hm(x: dict | None) -> str:
        return f"{(x or {}).get('hour', 0):02d}:{(x or {}).get('minute', 0):02d}" if x else ""

    return sorted(f"{(x.get('open') or {}).get('day')} {hm(x.get('open'))}-{hm(x.get('close'))}" for x in periods)


def _open_days(p: dict) -> list[int] | None:
    # 문을 여는 요일 (0=일요일 ~ 6=토요일). 영업시간 정보가 없으면 None
    periods = (p.get("regularOpeningHours") or {}).get("periods")
    if not periods:
        return None
    if _always_open(periods):
        return list(range(7))
    return sorted({(x.get("open") or {}).get("day") for x in periods if x.get("open")} - {None})


def _open_dates(p: dict) -> list[str] | None:
    # 앞으로 7일 동안 실제로 문을 여는 날짜. 특별 휴무, 임시 휴업이 반영됨
    periods = (p.get("currentOpeningHours") or {}).get("periods")
    # 24시간 영업이면 날짜별 정보가 첫날 하나뿐이라, 날짜로 보지 않고 매일 여는 것으로 둠
    if not periods or _always_open(periods):
        return None
    out = set()
    for x in periods:
        start = _date_of(x.get("open"))
        if not start:
            continue
        out.add(start)
        # 밤을 넘기거나 며칠 이어서 여는 경우(24시간 영업 등) 사이의 날짜도 여는 날로 넣음
        end = _date_of(x.get("close"))
        if end:
            d = date.fromisoformat(start)
            last = date.fromisoformat(end)
            close = x["close"]
            # 자정에 닫으면 그날은 열지 않은 것으로 봄
            if (close.get("hour") or 0) == 0 and (close.get("minute") or 0) == 0:
                last -= timedelta(days=1)
            while d < last:
                d += timedelta(days=1)
                out.add(d.isoformat())
    return sorted(out) or None


def _date_of(point: dict | None) -> str | None:
    d = (point or {}).get("date")
    if d and d.get("year"):
        return f"{d['year']:04d}-{d['month']:02d}-{d['day']:02d}"
    return None


CATEGORY_WORD = {"food": "맛집", "cafe": "카페", "bar": "이자카야", "shop": "가게"}


MAPS_LINK = re.compile(r"https?://(maps\.app\.goo\.gl|goo\.gl/maps|(www\.)?google\.[a-z.]+/maps)\S*")


def is_maps_link(text: str | None) -> bool:
    return bool(text and MAPS_LINK.match(text.strip()))


def resolve_maps_link(url: str) -> dict:
    # 유튜버가 설명란에 단 구글 지도 짧은 링크를 따라가면 주소에 가게 이름과 좌표가 들어 있음
    r = requests.get(url.strip(), allow_redirects=True, timeout=10, stream=True,
                     headers={"User-Agent": "Mozilla/5.0"})
    final = r.url
    r.close()
    name = re.search(r"/maps/place/([^/@?]+)", final)
    pos = re.search(r"@(-?\d+\.\d+),(-?\d+\.\d+)", final)
    q = parse_qs(urlparse(final).query).get("q", [None])[0]
    return {
        "name": unquote_plus(name.group(1)) if name else q,
        "lat": float(pos.group(1)) if pos else None,
        "lng": float(pos.group(2)) if pos else None,
    }


def build_query(c: dict) -> str:
    name = c.get("name_local") or c.get("name")
    address = None if is_maps_link(c.get("address")) else c.get("address")
    if name:
        parts = [name, c.get("area"), address]
    else:
        # 이름이 없으면 지역만으로 찾을 때 역이나 동네 자체가 잡혀서 메뉴와 종류를 같이 넣음
        reason = (c.get("reasons") or [""])[0]
        parts = [c.get("area"), reason, CATEGORY_WORD.get(c.get("category"), "")]
    return " ".join(p for p in parts if p).strip()


def search_place(query: str, near: tuple[float, float] | None = None) -> dict | None:
    if not config.GOOGLE_MAPS_API_KEY or not query:
        return None
    body = {"textQuery": query, "languageCode": "ko"}
    if near:
        body["locationBias"] = {"circle": {"center": {"latitude": near[0], "longitude": near[1]}, "radius": 300.0}}
    budget.check("search")
    r = requests.post(SEARCH_URL, headers=_headers("places."), json=body, timeout=15)
    budget.record("search")
    r.raise_for_status()
    places = r.json().get("places", [])
    return _to_result(places[0]) if places else None


def get_place(place_id: str) -> dict | None:
    # 이름으로 다시 찾으면 근처 다른 가게가 잡혀서, Check는 저장해 둔 id로 조회
    if not config.GOOGLE_MAPS_API_KEY or not place_id:
        return None
    budget.check("detail")
    r = requests.get(DETAIL_URL.format(place_id), headers=_headers(),
                     params={"languageCode": "ko"}, timeout=15)
    budget.record("detail")
    if r.status_code == 404:
        return None
    r.raise_for_status()
    return _to_result(r.json())
