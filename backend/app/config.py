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

# 로그인: Firebase 서비스 계정 키 파일 (GitHub에 올리지 않음), 카카오 앱 ID (카카오 콘솔 대시보드의 ID)
FIREBASE_KEY = os.getenv("FIREBASE_KEY", str(BASE_DIR / "firebase-key.json"))
KAKAO_APP_ID = os.getenv("KAKAO_APP_ID", "1713827")
# 웹 카카오 로그인: 돌아온 code를 토큰으로 바꿀 때 씀 (REST API 키, 클라이언트 시크릿을 켰으면 그 값)
KAKAO_REST_KEY = os.getenv("KAKAO_REST_KEY", "")
KAKAO_CLIENT_SECRET = os.getenv("KAKAO_CLIENT_SECRET", "")
KAKAO_REDIRECTS = [u.strip() for u in os.getenv(
    "KAKAO_REDIRECTS", "http://localhost:5000,https://pincheck-travel.netlify.app").split(",") if u.strip()]
