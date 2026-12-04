import requests

from . import config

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
    }


CATEGORY_WORD = {"food": "맛집", "cafe": "카페", "bar": "이자카야", "shop": "가게"}


def build_query(c: dict) -> str:
    name = c.get("name_local") or c.get("name")
    if name:
        parts = [name, c.get("area"), c.get("address")]
    else:
        # 이름이 없으면 지역만으로 찾을 때 역이나 동네 자체가 잡혀서 메뉴와 종류를 같이 넣음
        reason = (c.get("reasons") or [""])[0]
        parts = [c.get("area"), reason, CATEGORY_WORD.get(c.get("category"), "")]
    return " ".join(p for p in parts if p).strip()


def search_place(query: str) -> dict | None:
    if not config.GOOGLE_MAPS_API_KEY or not query:
        return None
    r = requests.post(SEARCH_URL, headers=_headers("places."),
                      json={"textQuery": query, "languageCode": "ko"}, timeout=15)
    r.raise_for_status()
    places = r.json().get("places", [])
    return _to_result(places[0]) if places else None


def get_place(place_id: str) -> dict | None:
    # 이름으로 다시 찾으면 근처 다른 가게가 잡혀서, Check는 저장해 둔 id로 조회
    if not config.GOOGLE_MAPS_API_KEY or not place_id:
        return None
    r = requests.get(DETAIL_URL.format(place_id), headers=_headers(),
                     params={"languageCode": "ko"}, timeout=15)
    if r.status_code == 404:
        return None
    r.raise_for_status()
    return _to_result(r.json())
