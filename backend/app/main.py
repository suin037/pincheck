from fastapi import BackgroundTasks, Depends, FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from . import auth, budget, check, db, pipeline

app = FastAPI(title="PinCheck API")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
db.init()


class MapIn(BaseModel):
    name: str = "우리 여행 지도"
    city: str | None = None
    depart_on: str | None = None
    return_on: str | None = None
    check_on: str | None = None


class MapEdit(BaseModel):
    name: str | None = None
    city: str | None = None
    depart_on: str | None = None
    return_on: str | None = None
    check_on: str | None = None


class AnalyzeIn(BaseModel):
    url: str
    use_video: bool = False


class SavePinsIn(BaseModel):
    job_id: str
    cids: list[int]
    by: str | None = None
    by_id: str | None = None


class MemberIn(BaseModel):
    name: str


class TodoIn(BaseModel):
    todo: str


class KakaoIn(BaseModel):
    access_token: str


class KakaoCodeIn(BaseModel):
    code: str
    redirect_uri: str


class MyMapsIn(BaseModel):
    map_ids: list[str]


def _need_map(map_id: str) -> dict:
    m = db.get_map(map_id)
    if not m:
        raise HTTPException(404, "지도를 찾을 수 없습니다")
    return m


@app.get("/")
def health():
    return {"ok": True, "service": "PinCheck"}


@app.post("/maps")
def create_map(body: MapIn):
    return db.create_map(body.name, body.city, body.depart_on, body.return_on, body.check_on)


@app.get("/maps/{map_id}")
def get_map(map_id: str):
    return _need_map(map_id)


@app.patch("/maps/{map_id}")
def edit_map(map_id: str, body: MapEdit):
    _need_map(map_id)
    return db.update_map(map_id, body.model_dump(exclude_unset=True))


@app.post("/maps/{map_id}/analyze")
def analyze(map_id: str, body: AnalyzeIn, bg: BackgroundTasks):
    # 분석은 오래 걸려서 job만 먼저 돌려주고 뒤에서 처리
    _need_map(map_id)
    try:
        budget.check("search")
    except budget.BudgetExceeded as e:
        raise HTTPException(503, str(e))
    job = db.reuse_job(db.create_job(map_id, body.url))
    if job["status"] == "pending":
        bg.add_task(pipeline.run_pin_job, job["id"], body.url, body.use_video)
    return job


@app.get("/jobs/{job_id}")
def get_job(job_id: str):
    j = db.get_job(job_id)
    if not j:
        raise HTTPException(404, "분석 작업을 찾을 수 없습니다")
    return j


@app.get("/maps/{map_id}/jobs")
def list_jobs(map_id: str):
    _need_map(map_id)
    return db.list_jobs(map_id)


@app.post("/maps/{map_id}/pins")
def save_pins(map_id: str, body: SavePinsIn):
    _need_map(map_id)
    j = db.get_job(body.job_id)
    if not j or j["status"] != "done":
        raise HTTPException(400, "분석이 끝난 작업만 저장할 수 있습니다")
    chosen = [c for c in j["candidates"] if c["cid"] in set(body.cids)]
    if body.by_id and body.by:
        db.set_member(map_id, body.by_id, body.by)
    return [db.add_pin(map_id, c, j["url"], body.by_id or body.by) for c in chosen]


@app.put("/maps/{map_id}/members/{member_id}")
def set_member(map_id: str, member_id: str, body: MemberIn):
    _need_map(map_id)
    db.set_member(map_id, member_id, body.name)
    return {"member_id": member_id, "name": body.name}


@app.get("/maps/{map_id}/pins")
def list_pins(map_id: str):
    _need_map(map_id)
    return db.list_pins(map_id)


# 폐업한 곳처럼 더 갈 일 없는 곳을 지도에서 뺌
@app.delete("/maps/{map_id}/pins/{pin_id}")
def delete_pin(map_id: str, pin_id: str):
    _need_map(map_id)
    if not db.delete_pin(map_id, pin_id):
        raise HTTPException(404, "pin not found")
    return {"deleted": True}


@app.patch("/maps/{map_id}/pins/{pin_id}")
def update_pin_todo(map_id: str, pin_id: str, body: TodoIn):
    # 가고 싶은 이유(할 일)를 직접 고침. 이미 핀체크인한 곳이면 바뀐 내용으로 바로 다시 확인
    _need_map(map_id)
    pin = db.get_pin(pin_id)
    if not pin or pin.get("map_id") != map_id:
        raise HTTPException(404, "장소를 찾지 못했어요")
    todo = body.todo.strip()
    if not todo or len(todo) > 40:
        raise HTTPException(400, "할 일은 1~40자로 적어 주세요")
    was_checked = bool(pin.get("check_status"))
    db.update_todo(pin_id, todo)
    if was_checked:
        status, detail = check.check_pin(db.get_pin(pin_id), db.get_map(map_id))
        db.set_check(pin_id, status, detail)
    return next(p for p in db.list_pins(map_id) if p["id"] == pin_id)


@app.post("/maps/{map_id}/pins/{pin_id}/confirm")
def confirm_pin(map_id: str, pin_id: str):
    # 확인 필요로 나온 곳을 사용자가 직접 확인하고 갈 수 있다고 바꿈
    _need_map(map_id)
    pin = db.get_pin(pin_id)
    if not pin or pin.get("map_id") != map_id:
        raise HTTPException(404, "장소를 찾지 못했어요")
    return {"status": check.CONFIRMED, **check.confirm(pin)}


@app.post("/maps/{map_id}/check")
def run_check(map_id: str):
    _need_map(map_id)
    return check.check_map(map_id)


@app.post("/auth/kakao")
def kakao_login(body: KakaoIn):
    # 카카오 토큰을 확인하고 Firebase 로그인용 토큰으로 바꿔 줌
    return {"token": auth.kakao_custom_token(body.access_token)}


@app.post("/auth/kakao/code")
def kakao_login_web(body: KakaoCodeIn):
    return {"token": auth.kakao_code_token(body.code, body.redirect_uri)}


@app.get("/me/maps")
def my_maps(user: dict = Depends(auth.need_user)):
    return db.list_user_maps(user["uid"])


@app.post("/me/maps")
def add_my_maps(body: MyMapsIn, user: dict = Depends(auth.need_user)):
    # 이 기기에 있던 지도를 계정에 합침
    db.add_user_maps(user["uid"], body.map_ids)
    return db.list_user_maps(user["uid"])


@app.delete("/me/maps/{map_id}")
def remove_my_map(map_id: str, user: dict = Depends(auth.need_user)):
    return {"deleted": db.remove_user_map(user["uid"], map_id)}



@app.delete("/me")
def delete_me(user: dict = Depends(auth.need_user)):
    db.delete_user(user["uid"])
    auth.delete_account(user["uid"])
    return {"deleted": True}
