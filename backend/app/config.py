import os
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")
# 앞 모델이 붐비면(503) 순서대로 다음 모델 사용
GEMINI_FALLBACKS = [m.strip() for m in os.getenv("GEMINI_FALLBACKS", "gemini-3.8-flash,gemini-3.7-flash").split(",") if m.strip()]
GEMINI_THINKING = os.getenv("GEMINI_THINKING", "LOW")
GOOGLE_MAPS_API_KEY = os.getenv("GOOGLE_MAPS_API_KEY", "")
DB_PATH = os.getenv("PINCHECK_DB", str(BASE_DIR / "pincheck.db"))

# 로그인: 키 파일이 있으면 그 파일로, 없으면 VM에 붙은 서비스 계정(기본 사용자 인증 정보)으로 Firebase에 접속
FIREBASE_KEY = os.getenv("FIREBASE_KEY", str(BASE_DIR / "firebase-key.json"))
FIREBASE_PROJECT = os.getenv("FIREBASE_PROJECT", "project-ee820278-a336-4987-ad8")
FIREBASE_SA = os.getenv("FIREBASE_SA", "514589417607-compute@developer.gserviceaccount.com")
# 카카오 앱 ID (카카오 콘솔 대시보드의 ID)
KAKAO_APP_ID = os.getenv("KAKAO_APP_ID", "1713827")
# 웹 카카오 로그인: 돌아온 code를 토큰으로 바꿀 때 씀 (REST API 키, 클라이언트 시크릿을 켰으면 그 값)
KAKAO_REST_KEY = os.getenv("KAKAO_REST_KEY", "")
KAKAO_CLIENT_SECRET = os.getenv("KAKAO_CLIENT_SECRET", "")
KAKAO_REDIRECTS = [u.strip() for u in os.getenv(
    "KAKAO_REDIRECTS", "http://localhost:5000,https://pincheck-travel.netlify.app").split(",") if u.strip()]
# 회원 탈퇴 때 카카오 연결 끊기에 씀 (카카오 콘솔 > 플랫폼 키 > 어드민 키). 비워 두면 건너뜀
KAKAO_ADMIN_KEY = os.getenv("KAKAO_ADMIN_KEY", "")
