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

# 지도 요금 안전장치: 달마다 무료 범위를 뺀 예상 요금이 이 금액(달러)에 닿으면 서버가 지도 요청을 멈춤
# 기본 240달러(약 35만 원) = 체험 크레딧 40만 원에서 VM과 환율 여유분 5만 원을 뺀 값
PLACES_BUDGET_USD = float(os.getenv("PLACES_BUDGET_USD", "240"))
PLACES_FREE_PER_MONTH = int(os.getenv("PLACES_FREE_PER_MONTH", "1000"))
# 1,000건당 요금(달러). 영업시간, 홈페이지까지 받아서 둘 다 Enterprise 등급
PLACES_PRICE = {"search": 35.0, "detail": 20.0}
