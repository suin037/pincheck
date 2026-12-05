from concurrent.futures import ThreadPoolExecutor

from . import db, extract, places, sources

# 공항, 숙소는 처음부터 체크하지 않음
NOT_DEFAULT = {"lodging", "transport"}


def _find(c: dict) -> tuple[dict | None, str | None]:
    try:
        link = c.get("map_url") or (c.get("address") if places.is_maps_link(c.get("address")) else None)
        if link:
            # 설명란 지도 링크가 있으면 거기 나온 이름과 좌표 근처에서 찾아서 가장 정확함
            try:
                info = places.resolve_maps_link(link)
                near = (info["lat"], info["lng"]) if info["lat"] is not None else None
                found = places.search_place(info["name"] or places.build_query(c), near)
                if found:
                    return found, None
            except Exception:
                pass
        return places.search_place(places.build_query(c)), None
    except Exception as e:
        return None, str(e)[:200]


def _is_region(place: dict | None) -> bool:
    # 도시나 동네가 잡히면 영업 상태가 없어서 Check를 할 수 없으니 처음부터 체크하지 않음
    return place is not None and not place.get("business_status")


def build_candidates(raw: list[dict]) -> list[dict]:
    with ThreadPoolExecutor(max_workers=6) as ex:
        found = list(ex.map(_find, raw))

    out = []
    for i, (c, (place, err)) in enumerate(zip(raw, found)):
        no_name = not c.get("name")
        out.append({
            "cid": i,
            **c,
            "place": place,
            "place_error": err,
            "needs_name_check": no_name,
            # 이름 없이 찾은 장소는 틀릴 수 있어서 추정으로 표시
            "place_is_guess": no_name and place is not None,
            "default_selected": c.get("category") not in NOT_DEFAULT and not _is_region(place),
        })
    return out


def _bigrams(s: str) -> set[str]:
    s = s.replace(" ", "")
    return {s[i:i + 2] for i in range(len(s) - 1)}


def _overlap(a: str, b: str) -> int:
    # 두 글자씩 묶어서 겹치는 수 (한 글자 단위면 '에', '는' 같은 글자 때문에 엉뚱한 줄이 잡힘)
    return len(_bigrams(a) & _bigrams(b))


def fix_times(raw: list[dict], segments: list) -> None:
    # 모델이 적은 시간은 틀릴 때가 있어서, 근거 문장과 가장 비슷한 자막 줄의 시간으로 바꿈
    if not segments:
        return
    for c in raw:
        ev = (c.get("evidence") or "").replace("화면:", "")
        if not ev:
            continue
        best = max(segments, key=lambda s: _overlap(ev, s.text))
        if _overlap(ev, best.text) >= 3:
            c["time_sec"] = int(best.start)


GENERIC_WORDS = ("이자카야", "맛집", "식당", "음식점", "술집", "카페", "가게",
                 "라멘집", "초밥집", "스시집", "고깃집", "야키니쿠집", "빵집")


def is_generic_name(name: str | None, area: str | None = None) -> bool:
    # "고쿠라역 이자카야"처럼 위치와 종류만 있는 이름은 가게 이름으로 보지 않음
    n = (name or "").strip()
    for w in GENERIC_WORDS:
        if n.endswith(w):
            rest = n[: -len(w)].strip()
            return not rest or rest.endswith(("역", "근처", "앞")) or bool(area and rest in area)
    return False


def clear_generic_names(raw: list[dict]) -> None:
    # 모델이 규칙을 안 지키고 일반 이름을 넣는 경우가 있어서, 비워 두고 화면 다시 보기로 넘김
    for c in raw:
        if is_generic_name(c.get("name"), c.get("area")):
            c["area"] = c.get("area") or c["name"]
            c["name"] = None
            c["name_local"] = None


def _same_place(a: dict, b: dict) -> bool:
    na = (a.get("name") or "").replace(" ", "")
    nb = (b.get("name") or "").replace(" ", "")
    if na and nb:
        return na in nb or nb in na
    if na or nb:
        return False
    # 둘 다 이름이 없으면 비슷한 시간에 비슷한 이유일 때만 같은 곳으로 봄
    ta, tb = a.get("time_sec"), b.get("time_sec")
    close = isinstance(ta, int) and isinstance(tb, int) and abs(ta - tb) <= 3
    return close and _overlap(" ".join(a.get("reasons") or []), " ".join(b.get("reasons") or [])) >= 2


def merge_missed(raw: list[dict], extra: list[dict]) -> list[dict]:
    out = list(raw)
    for c in extra:
        if not any(_same_place(c, r) for r in out):
            out.append(c)
    return out


def fill_names(raw: list[dict], youtube_id: str) -> None:
    targets = [c for c in raw if not c.get("name") and isinstance(c.get("time_sec"), int)]

    def ask(c):
        hint = f"{c.get('area') or ''} {', '.join(c.get('reasons') or [])}".strip()
        try:
            return extract.name_from_scene(youtube_id, c["time_sec"], hint)
        except Exception:
            return {}

    with ThreadPoolExecutor(max_workers=4) as ex:
        for c, found in zip(targets, ex.map(ask, targets)):
            if found.get("name"):
                c["name"] = found["name"]
                c["name_local"] = found.get("name_local") or c.get("name_local")
                c["evidence"] = f"화면: {found.get('evidence') or found['name']}"


def analyze(url: str, use_video: bool = False) -> list[dict]:
    vt = sources.fetch_video_text(url)
    yt_id = vt.video_id if use_video and vt.platform == "youtube" else None
    text = vt.as_prompt_text()
    raw = extract.extract_places(text, youtube_id=yt_id)
    try:
        raw = merge_missed(raw, extract.find_missed(text, raw, youtube_id=yt_id))
    except Exception:
        pass  # 다시 찾기가 실패해도 처음 결과는 살림
    fix_times(raw, vt.segments)
    clear_generic_names(raw)
    if yt_id:
        fill_names(raw, yt_id)
    return build_candidates(raw)


def run_pin_job(job_id: str, url: str, use_video: bool = False) -> None:
    try:
        db.finish_job(job_id, candidates=analyze(url, use_video))
    except Exception as e:
        db.finish_job(job_id, error=friendly_error(e))


def friendly_error(e: Exception) -> str:
    text = f"{type(e).__name__}: {e}"
    # 여러 사람이 동시에 쓰면 Gemini 무료 한도에 걸려서, 다시 하면 되는 경우를 따로 안내
    if any(code in text for code in ("429", "503", "RESOURCE_EXHAUSTED", "UNAVAILABLE")):
        return "지금 분석하는 사람이 많아요. 1분쯤 뒤에 다시 해 주세요."
    if "Unsupported URL" in text or "is not a valid URL" in text:
        return "이 링크는 아직 분석할 수 없어요. 유튜브나 인스타그램 링크를 넣어 주세요."
    return text[:300]
