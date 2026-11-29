import json
import sqlite3
import uuid
from datetime import datetime, timezone

from . import config

SCHEMA = """
CREATE TABLE IF NOT EXISTS maps (
    id TEXT PRIMARY KEY, name TEXT, created_at TEXT
);
CREATE TABLE IF NOT EXISTS jobs (
    id TEXT PRIMARY KEY, map_id TEXT, url TEXT, status TEXT,
    candidates TEXT, error TEXT, created_at TEXT, finished_at TEXT
);
CREATE TABLE IF NOT EXISTS pins (
    id TEXT PRIMARY KEY, map_id TEXT, name TEXT, area TEXT, category TEXT,
    reasons TEXT, period TEXT, source_url TEXT, time_sec INTEGER,
    place TEXT, check_status TEXT, check_detail TEXT, checked_at TEXT, created_at TEXT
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


def _row(r, json_cols=()):
    if r is None:
        return None
    d = dict(r)
    for k in json_cols:
        d[k] = json.loads(d[k]) if d.get(k) else None
    return d


def _dumps(v):
    return json.dumps(v, ensure_ascii=False) if v is not None else None


def create_map(name: str) -> dict:
    m = {"id": new_id(), "name": name, "created_at": now()}
    with conn() as c:
        c.execute("INSERT INTO maps VALUES (:id, :name, :created_at)", m)
    return m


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


def get_job(job_id: str) -> dict | None:
    with conn() as c:
        return _row(c.execute("SELECT * FROM jobs WHERE id=?", (job_id,)).fetchone(), JOB_JSON)


def list_jobs(map_id: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM jobs WHERE map_id=? ORDER BY created_at DESC", (map_id,)).fetchall()
    return [_row(r, JOB_JSON) for r in rows]


def add_pin(map_id: str, cand: dict, source_url: str) -> dict:
    place = cand.get("place") or {}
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
    }
    with conn() as c:
        c.execute("INSERT INTO pins (id, map_id, name, area, category, reasons, period, source_url, "
                  "time_sec, place, created_at) VALUES (:id, :map_id, :name, :area, :category, :reasons, "
                  ":period, :source_url, :time_sec, :place, :created_at)", p)
    return get_pin(p["id"])


def get_pin(pin_id: str) -> dict | None:
    with conn() as c:
        return _row(c.execute("SELECT * FROM pins WHERE id=?", (pin_id,)).fetchone(), PIN_JSON)


def list_pins(map_id: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM pins WHERE map_id=? ORDER BY created_at", (map_id,)).fetchall()
    return [_row(r, PIN_JSON) for r in rows]


def set_check(pin_id: str, status: str, detail: dict) -> None:
    with conn() as c:
        c.execute("UPDATE pins SET check_status=?, check_detail=?, checked_at=? WHERE id=?",
                  (status, _dumps(detail), now(), pin_id))
