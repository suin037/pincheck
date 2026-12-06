# 서버 없이 링크 하나 분석해 보기
# python try_link.py "링크"           자막·캡션만 사용
# python try_link.py "링크" --video   유튜브는 영상 화면까지 같이 분석
import json
import sys
import time

from app import extract, pipeline, sources

url = sys.argv[1]
use_video = "--video" in sys.argv

t0 = time.time()
vt = sources.fetch_video_text(url)
t1 = time.time()
print(f"[1] 영상 텍스트 {t1 - t0:.1f}초 | 자막 {len(vt.segments)}줄, 설명 {len(vt.description)}자")

yt_id = vt.video_id if use_video and vt.platform == "youtube" else None
text = vt.as_prompt_text()
raw = extract.extract_places(text, youtube_id=yt_id)
t2 = time.time()
mode = "영상+자막" if yt_id else "자막만"
print(f"[2] LLM 추출({mode}, {extract.last_model}) {t2 - t1:.1f}초 | 후보 {len(raw)}곳")

first = len(raw)
raw = pipeline.merge_missed(raw, extract.find_missed(text, raw, youtube_id=yt_id))
t2b = time.time()
print(f"[2-1] 놓친 곳 다시 찾기 {t2b - t2:.1f}초 | {first}곳 → {len(raw)}곳")
t2 = t2b

pipeline.fix_times(raw, vt.segments)
pipeline.clear_generic_names(raw)
if yt_id:
    before = sum(1 for c in raw if not c.get("name"))
    pipeline.fill_names(raw, yt_id)
    after = sum(1 for c in raw if not c.get("name"))
    t2b = time.time()
    print(f"[2-2] 장면 다시 보기 {t2b - t2:.1f}초 | 이름 없는 후보 {before}곳 → {after}곳")
    t2 = t2b

cands = pipeline.build_candidates(raw)
t3 = time.time()
print(f"[3] 장소 찾기 {t3 - t2:.1f}초 | 총 {t3 - t0:.1f}초\n")

for c in cands:
    p = c["place"] or {}
    mark = "☑" if c["default_selected"] else "☐"
    t = c.get("time_sec")
    ts = f"{t // 60}:{t % 60:02d}" if isinstance(t, int) else "--:--"
    guess = " (추정)" if c["place_is_guess"] else ""
    print(f"{mark} {ts}  {c.get('name') or '(이름 확인 필요)'} | {c.get('area')} | {', '.join(c.get('reasons') or [])}")
    print(f"      → 할 일: {c.get('todo')} | {c.get('city')} · {c.get('town')}")
    print(f"      → Places{guess}: {p.get('display_name')} / {p.get('business_status')}")
    if (c.get("evidence") or "").startswith("화면"):
        print(f"      → {c['evidence']}")

with open("last_result.json", "w", encoding="utf-8") as f:
    json.dump(cands, f, ensure_ascii=False, indent=1)
print("\n전체 결과는 last_result.json에 저장")
