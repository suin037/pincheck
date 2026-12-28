import requests
from fastapi import Header, HTTPException

from . import config

_app = None


def _firebase():
    # 키 파일은 로그인 기능을 쓸 때 처음 한 번만 읽음
    global _app
    if _app is None:
        import os

        import firebase_admin
        from firebase_admin import credentials

        if os.path.exists(config.FIREBASE_KEY):
            cred = credentials.Certificate(config.FIREBASE_KEY)
        else:
            # 키 파일 생성이 막힌 프로젝트: VM의 서비스 계정으로 접속하고, 카카오 로그인 토큰 서명은 IAM에 맡김
            cred = credentials.ApplicationDefault()
        _app = firebase_admin.initialize_app(cred, {"projectId": config.FIREBASE_PROJECT,
                                                    "serviceAccountId": config.FIREBASE_SA})
    return _app


def verify_token(token: str) -> dict:
    from firebase_admin import auth

    return auth.verify_id_token(token, app=_firebase())


def need_user(authorization: str | None = Header(None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "로그인이 필요해요")
    try:
        d = verify_token(authorization[7:])
    except Exception:
        raise HTTPException(401, "로그인이 만료됐어요. 다시 로그인해 주세요")
    return {"uid": d["uid"], "name": d.get("name"), "picture": d.get("picture")}


def _kakao(path: str, access_token: str) -> dict:
    r = requests.get(f"https://kapi.kakao.com{path}", headers={"Authorization": f"Bearer {access_token}"}, timeout=10)
    if r.status_code != 200:
        raise HTTPException(401, "카카오 로그인을 확인하지 못했어요")
    return r.json()


def kakao_custom_token(access_token: str) -> str:
    # 다른 앱에서 받은 카카오 토큰은 받지 않음
    if str(_kakao("/v1/user/access_token_info", access_token).get("app_id")) != config.KAKAO_APP_ID:
        raise HTTPException(401, "PinCheck에서 받은 카카오 로그인이 아니에요")
    info = _kakao("/v2/user/me", access_token)
    profile = (info.get("kakao_account") or {}).get("profile") or {}
    fields = {k: v for k, v in {"display_name": profile.get("nickname"),
                                "photo_url": profile.get("profile_image_url")}.items() if v}

    from firebase_admin import auth

    app = _firebase()
    uid = f"kakao:{info['id']}"
    try:
        auth.update_user(uid, app=app, **fields)
    except auth.UserNotFoundError:
        auth.create_user(uid=uid, app=app, **fields)
    token = auth.create_custom_token(uid, app=app)
    return token.decode() if isinstance(token, bytes) else token


def kakao_code_token(code: str, redirect_uri: str) -> str:
    # 웹은 카카오 로그인 페이지에서 돌아온 code를 여기서 카카오 토큰으로 바꾼 뒤 위와 같이 처리
    if redirect_uri not in config.KAKAO_REDIRECTS:
        raise HTTPException(400, "등록되지 않은 주소예요")
    data = {"grant_type": "authorization_code", "client_id": config.KAKAO_REST_KEY,
            "redirect_uri": redirect_uri, "code": code}
    if config.KAKAO_CLIENT_SECRET:
        data["client_secret"] = config.KAKAO_CLIENT_SECRET
    r = requests.post("https://kauth.kakao.com/oauth/token", data=data, timeout=10)
    body = r.json() if r.headers.get("content-type", "").startswith("application/json") else {}
    if r.status_code != 200 or "access_token" not in body:
        # 원인을 알 수 있게 카카오 오류 번호(KOE...)를 같이 보여 줌
        code = body.get("error_code") or body.get("error") or r.status_code
        print("kakao token error", r.status_code, r.text[:300], flush=True)
        raise HTTPException(401, f"카카오 로그인을 마치지 못했어요 ({code}). 다시 시도해 주세요")
    return kakao_custom_token(r.json()["access_token"])


def delete_account(uid: str) -> None:
    # 카카오 계정이면 PinCheck와의 연결도 끊고, Firebase 계정을 지움
    if uid.startswith("kakao:") and config.KAKAO_ADMIN_KEY:
        requests.post("https://kapi.kakao.com/v1/user/unlink",
                      headers={"Authorization": f"KakaoAK {config.KAKAO_ADMIN_KEY}"},
                      data={"target_id_type": "user_id", "target_id": uid.split(":", 1)[1]}, timeout=10)
    from firebase_admin import auth

    try:
        auth.delete_user(uid, app=_firebase())
    except auth.UserNotFoundError:
        pass
