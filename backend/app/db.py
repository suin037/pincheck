import json
import sqlite3
import uuid
from datetime import datetime, timezone

from . import config

SCHEMA = """
CREATE TABLE IF NOT EXISTS maps (
    id TEXT PRIMARY KEY, name TEXT, created_at TEXT,
    city TEXT, depart_on TEXT, return_on TEXT, check_on TEXT
);
CREATE TABLE IF NOT EXISTS jobs (
    id TEXT PRIMARY KEY, map_id TEXT, url TEXT, status TEXT,
    candidates TEXT, error TEXT, created_at TEXT, finished_at TEXT
);
CREATE TABLE IF NOT EXISTS pins (
    id TEXT PRIMARY KEY, map_id TEXT, name TEXT, area TEXT, category TEXT,
    reasons TEXT, period TEXT, source_url TEXT, time_sec INTEGER,
    place TEXT, check_status TEXT, check_detail TEXT, checked_at TEXT, created_at TEXT,
    saved_by TEXT, todo TEXT, city TEXT, town TEXT
);
CREATE TABLE IF NOT EXISTS members (
    map_id TEXT, member_id TEXT, name TEXT, PRIMARY KEY (map_id, member_id)
);
CREATE TABLE IF NOT EXISTS api_usage (
    month TEXT, kind TEXT, count INTEGER DEFAULT 0, PRIMARY KEY (month, kind)
);
CREATE TABLE IF NOT EXISTS user_maps (
    uid TEXT, map_id TEXT, added_at TEXT, PRIMARY KEY (uid, map_id)
);
"""

JOB_JSON = ("candidates",)
PIN_JSON = ("reasons", "place", "check_detail")


def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def new_id() -> str:
    return uuid.uuid4().hex[:8]


def conn() -> sqlite3.Connection:
    c = sqlite3.connect(config.DB_PATH)
    c.row_factory = sqlite3.Row
    return c


def init() -> None:
    with conn() as c:
        c.executescript(SCHEMA)
        # 예전에 만든 DB에는 나중에 생긴 칸이 없어서 추가
        for table, col in (("pins", "saved_by"), ("pins", "todo"), ("pins", "city"), ("pins", "town"),
                           ("maps", "city"), ("maps", "depart_on"), ("maps", "return_on"),
                           ("maps", "check_on"), ("pins", "todo_by_user")):
            cols = [r["name"] for r in c.execute(f"PRAGMA table_info({table})")]
            if col not in cols:
                c.execute(f"ALTER TABLE {table} ADD COLUMN {col} TEXT")


def _row(r, json_cols=()):
    if r is None:
        return None
    d = dict(r)
    for k in json_cols:
        d[k] = json.loads(d[k]) if d.get(k) else None
    return d


def _dumps(v):
    return json.dumps(v, ensure_ascii=False) if v is not None else None


def create_map(name: str, city: str | None = None, depart_on: str | None = None,
               return_on: str | None = None, check_on: str | None = None) -> dict:
    # check_on이 비어 있으면 앱에서 출발 하루 전을 핀체크인하는 날로 씀
    m = {"id": new_id(), "name": name, "created_at": now(),
         "city": city, "depart_on": depart_on, "return_on": return_on, "check_on": check_on}
    with conn() as c:
        c.execute("INSERT INTO maps (id, name, created_at, city, depart_on, return_on, check_on) "
                  "VALUES (:id, :name, :created_at, :city, :depart_on, :return_on, :check_on)", m)
    return m


def update_map(map_id: str, fields: dict) -> dict | None:
    keys = [k for k in ("name", "city", "depart_on", "return_on", "check_on") if k in fields]
    if keys:
        with conn() as c:
            c.execute(f"UPDATE maps SET {', '.join(f'{k}=?' for k in keys)} WHERE id=?",
                      [fields[k] for k in keys] + [map_id])
    return get_map(map_id)


def get_map(map_id: str) -> dict | None:
    with conn() as c:
        return _row(c.execute("SELECT * FROM maps WHERE id=?", (map_id,)).fetchone())


def create_job(map_id: str, url: str) -> dict:
    j = {"id": new_id(), "map_id": map_id, "url": url, "status": "pending", "created_at": now()}
    with conn() as c:
        c.execute("INSERT INTO jobs (id, map_id, url, status, created_at) "
                  "VALUES (:id, :map_id, :url, :status, :created_at)", j)
    return j


def finish_job(job_id: str, candidates=None, error=None) -> None:
    status = "error" if error else "done"
    with conn() as c:
        c.execute("UPDATE jobs SET status=?, candidates=?, error=?, finished_at=? WHERE id=?",
                  (status, _dumps(candidates or []), error, now(), job_id))


def reuse_job(job: dict) -> dict:
    # 같은 영상을 전에 분석해 가게를 찾았으면 그 결과를 바로 씀 (예시 영상, 같은 링크 재공유)
    with conn() as c:
        row = c.execute("SELECT candidates FROM jobs WHERE url=? AND status='done' AND candidates != '[]' "
                        "ORDER BY finished_at DESC LIMIT 1", (job["url"],)).fetchone()
    if not row:
        return job
    finish_job(job["id"], json.loads(row[0]))
    return get_job(job["id"])


def get_job(job_id: str) -> dict | None:
    with conn() as c:
        return _row(c.execute("SELECT * FROM jobs WHERE id=?", (job_id,)).fetchone(), JOB_JSON)


def list_jobs(map_id: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM jobs WHERE map_id=? ORDER BY created_at DESC", (map_id,)).fetchall()
    return [_row(r, JOB_JSON) for r in rows]


def _merge(a: list, b: list) -> list:
    return a + [x for x in b if x not in a]


def add_pin(map_id: str, cand: dict, source_url: str, saved_by: str | None = None) -> dict:
    place = cand.get("place") or {}
    # 친구가 같은 가게를 또 저장하면 핀을 늘리지 않고 이유와 저장한 사람만 합침
    same = next((p for p in _pins_raw(map_id)
                 if place.get("place_id") and (p.get("place") or {}).get("place_id") == place["place_id"]), None)
    if same:
        reasons = _merge(same.get("reasons") or [], cand.get("reasons") or [])
        names = _merge([n for n in (same.get("saved_by") or "").split(", ") if n], [saved_by] if saved_by else [])
        with conn() as c:
            c.execute("UPDATE pins SET reasons=?, saved_by=?, todo=COALESCE(todo, ?) WHERE id=?",
                      (_dumps(reasons), ", ".join(names) or None, cand.get("todo"), same["id"]))
        return get_pin(same["id"])
    p = {
        "id": new_id(),
        "map_id": map_id,
        "name": cand.get("name") or place.get("display_name"),
        "area": cand.get("area"),
        "category": cand.get("category"),
        "reasons": _dumps(cand.get("reasons") or []),
        "period": cand.get("period"),
        "source_url": source_url,
        "time_sec": cand.get("time_sec"),
        "place": _dumps(cand.get("place")),
        "created_at": now(),
        "saved_by": saved_by,
        "todo": cand.get("todo"),
        "city": cand.get("city"),
        "town": cand.get("town"),
    }
    with conn() as c:
        c.execute("INSERT INTO pins (id, map_id, name, area, category, reasons, period, source_url, "
                  "time_sec, place, created_at, saved_by, todo, city, town) VALUES (:id, :map_id, :name, "
                  ":area, :category, :reasons, :period, :source_url, :time_sec, :place, :created_at, "
                  ":saved_by, :todo, :city, :town)", p)
    return get_pin(p["id"])


def get_pin(pin_id: str) -> dict | None:
    with conn() as c:
        return _row(c.execute("SELECT * FROM pins WHERE id=?", (pin_id,)).fetchone(), PIN_JSON)


def _pins_raw(map_id: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM pins WHERE map_id=? ORDER BY created_at", (map_id,)).fetchall()
    return [_row(r, PIN_JSON) for r in rows]


def list_pins(map_id: str) -> list[dict]:
    # saved_by에는 기기마다 만든 id를 넣어 두고, 보여 줄 때 지금 이름으로 바꿈 (이름을 바꿔도 반영되게)
    names = member_names(map_id)
    pins = _pins_raw(map_id)
    for p in pins:
        ids = [x for x in (p.get("saved_by") or "").split(", ") if x]
        p["saved_by_ids"] = ids
        if ids:
            # 같은 사람이 기기 id와 계정 id로 두 번 담았으면 이름은 한 번만
            p["saved_by"] = ", ".join(dict.fromkeys(names.get(x, x) for x in ids))
    return pins


def update_todo(pin_id: str, todo: str) -> None:
    # 여행자가 할 일을 직접 고치면 예전 핀체크인 결과는 맞지 않으니 비움
    with conn() as c:
        c.execute("UPDATE pins SET todo=?, todo_by_user='1', check_status=NULL, check_detail=NULL, checked_at=NULL "
                  "WHERE id=?", (todo, pin_id))


def delete_pin(map_id: str, pin_id: str) -> bool:
    with conn() as c:
        cur = c.execute("DELETE FROM pins WHERE id=? AND map_id=?", (pin_id, map_id))
    return cur.rowcount > 0


def set_member(map_id: str, member_id: str, name: str) -> None:
    with conn() as c:
        c.execute("INSERT INTO members (map_id, member_id, name) VALUES (?, ?, ?) "
                  "ON CONFLICT(map_id, member_id) DO UPDATE SET name=excluded.name", (map_id, member_id, name))


def member_names(map_id: str) -> dict:
    with conn() as c:
        rows = c.execute("SELECT member_id, name FROM members WHERE map_id=?", (map_id,)).fetchall()
    return {r["member_id"]: r["name"] for r in rows}


def set_check(pin_id: str, status: str, detail: dict) -> None:
    with conn() as c:
        c.execute("UPDATE pins SET check_status=?, check_detail=?, checked_at=? WHERE id=?",
                  (status, _dumps(detail), now(), pin_id))


# 로그인한 계정에 지도 목록을 저장해 다른 기기에서도 같은 지도를 열 수 있게 함
def add_user_maps(uid: str, map_ids: list[str]) -> None:
    with conn() as c:
        for map_id in map_ids:
            if c.execute("SELECT 1 FROM maps WHERE id=?", (map_id,)).fetchone():
                c.execute("INSERT OR IGNORE INTO user_maps (uid, map_id, added_at) VALUES (?, ?, ?)",
                          (uid, map_id, now()))


def list_user_maps(uid: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT m.* FROM user_maps u JOIN maps m ON m.id = u.map_id "
                         "WHERE u.uid=? ORDER BY u.added_at DESC", (uid,)).fetchall()
    return [_row(r) for r in rows]


def remove_user_map(uid: str, map_id: str) -> bool:
    with conn() as c:
        cur = c.execute("DELETE FROM user_maps WHERE uid=? AND map_id=?", (uid, map_id))
    return cur.rowcount > 0


# 회원 탈퇴: 계정에 연결한 지도 목록을 지우고, 친구 지도에 담은 곳은 남기되 이름을 "탈퇴한 사용자"로 바꿈
def delete_user(uid: str) -> None:
    with conn() as c:
        c.execute("DELETE FROM user_maps WHERE uid=?", (uid,))
        rows = c.execute("SELECT id, map_id, saved_by FROM pins WHERE saved_by LIKE ?", (f"%{uid}%",)).fetchall()
        for r in rows:
            ids = ["left" if x == uid else x for x in (r["saved_by"] or "").split(", ") if x]
            c.execute("UPDATE pins SET saved_by=? WHERE id=?", (", ".join(dict.fromkeys(ids)), r["id"]))
            c.execute("INSERT OR REPLACE INTO members (map_id, member_id, name) VALUES (?, 'left', '탈퇴한 사용자')",
                      (r["map_id"],))
        c.execute("DELETE FROM members WHERE member_id=?", (uid,))


# 지도 API 요청 수를 달마다 셈 (요금 안전장치용)
def add_usage(month: str, kind: str) -> None:
    with conn() as c:
        c.execute("INSERT INTO api_usage (month, kind, count) VALUES (?, ?, 1) "
                  "ON CONFLICT(month, kind) DO UPDATE SET count = count + 1", (month, kind))


def usage_rows() -> list[dict]:
    with conn() as c:
        return [dict(r) for r in c.execute("SELECT month, kind, count FROM api_usage ORDER BY month, kind")]
