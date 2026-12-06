# PinCheck

SNS 여행 영상 링크 하나로 가게와 **가고 싶은 이유**를 함께 지도에 저장하고(Pin),
출발 전에 그 이유가 아직 가능한지 확인해 주는(Check) 서비스.

```
pincheck/
├─ backend/   FastAPI 서버 (Pin 분석, Check)
└─ app/       Flutter 앱 (안드로이드, 개발 중에는 Chrome)
```

## 1. 서버 실행 (Windows)

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env      # .env를 열어 API 키 입력
python -m uvicorn app.main:app --reload
```

브라우저에서 http://127.0.0.1:8000/docs 를 열면 API를 바로 눌러 볼 수 있다.

### 필요한 키
| 키 | 발급처 | 용도 |
|---|---|---|
| `GEMINI_API_KEY` | Google AI Studio | 영상 텍스트에서 가게와 이유 추출 |
| `GOOGLE_MAPS_API_KEY` | Google Cloud 콘솔 (Places API (New) 사용 설정) | 실제 가게 위치, 영업 상태 |

### 링크 하나 바로 분석해 보기
```powershell
python try_link.py "https://www.youtube.com/shorts/3aC9jRjOZSk"           # 자막·캡션만
python try_link.py "https://www.youtube.com/shorts/3aC9jRjOZSk" --video   # 유튜브 영상 화면까지
```
단계별 걸린 시간과 후보 목록이 나오고, 전체 결과는 `last_result.json`에 저장된다.

`--video`는 두 단계로 분석한다.
1. 자막과 영상 전체로 가게 후보와 가고 싶은 이유를 뽑는다.
2. 가게 이름을 못 찾은 후보만 그 장면 앞뒤를 잘라 다시 보고, 화면 자막이나 간판에서 이름을 읽는다.

모델 이름을 바꿀 수 있는지, 응답 속도는 어떤지 확인하려면:
```powershell
python check_speed.py gemini-3.5-flash-lite gemini-3.8-flash
```

### 출발 전 확인 바로 해 보기
```powershell
python try_check.py 지도id
```
저장한 곳마다 결과(유효 / 종료 / 변경 / 확인 불가), 판단 문장, 확인 방법(홈페이지 / 검색), 근거 원문, 출처가 나온다.

Check는 두 단계로 확인한다.
1. Places 영업 상태: 폐업이면 종료, 임시 휴업이면 변경.
2. 영업 중이면 가고 싶은 이유를 확인: 가게 홈페이지 글을 가져와(requests, BeautifulSoup) Gemini가 저장한 이유와 대조한다. 홈페이지가 없거나 답을 못 찾으면 Gemini 구글 검색으로 공식 SNS와 예약 사이트를 찾아본다.

### 테스트
```powershell
python -m pytest -q
```
외부 API 없이 전체 흐름(지도 생성 → 분석 → 후보 → 핀 저장 → Check)을 확인한다.

## 2. 앱 실행 (Chrome)

Flutter SDK가 필요하다(`flutter doctor`에서 Flutter, Chrome 항목 확인). 서버를 먼저 켜 둔 상태에서:

```powershell
cd app
flutter pub get
flutter run -d chrome --web-port 5000 --dart-define=MAPS_KEY=웹지도키
```

웹 지도 키는 서버 키와 따로 만든다. 브라우저에 그대로 보이는 키라서 아래처럼 제한한다.
- API 제한: Maps JavaScript API만
- 웹사이트 제한: `http://localhost:5000/*` (배포하면 그 주소도 추가)

키 없이 실행하면 지도 탭에 안내 문구만 나오고 나머지 기능은 그대로 쓸 수 있다.

앱은 기본으로 `http://127.0.0.1:8000` 서버를 부른다. 다른 주소의 서버를 쓰려면:
```powershell
flutter run -d chrome --dart-define=API_URL=https://서버주소
```

앱 테스트:
```powershell
cd app
flutter test
```

## 3. API 흐름

| 순서 | 요청 | 설명 |
|---|---|---|
| 1 | `POST /maps` | 지도 만들기 (id를 친구와 공유) |
| 2 | `POST /maps/{map_id}/analyze` `{"url": ...}` | 영상 링크 분석 시작 → `job_id` |
| 3 | `GET /jobs/{job_id}` | 분석 결과: 후보(가게, 이유, 영상 속 시간, 위치) |
| 4 | `POST /maps/{map_id}/pins` `{"job_id", "cids"}` | 고른 후보를 핀으로 저장 |
| 5 | `GET /maps/{map_id}/pins` | 지도에 그릴 핀 |
| 6 | `POST /maps/{map_id}/check` | 출발 전 확인 (유효 / 종료 / 변경 / 확인 불가) |

## 4. 진행 상황
- [x] Pin: 유튜브 자막·인스타 캡션 → LLM 추출 → Places 위치
- [x] Pin: 화면 자막 읽기 (이름 없는 후보만, 자막 시간 앞뒤 장면을 Gemini에 다시 보여 줌)
- [x] Pin: 놓친 곳 다시 찾기 (찾은 목록을 보여 주고 빠진 장소만 한 번 더 추출)
- [x] Check 1단계: Places 영업 상태 (장소 ID로 정확히 재조회)
- [x] Flutter 앱: 링크 입력, 분석 대기, 후보 선택, 저장한 곳 목록
- [x] Flutter 앱: 지도에 핀 표시 (찾기 / 지도 탭)
- [x] Flutter 앱: 출발 전 확인 버튼, 상태 배지(유효 / 종료 / 변경 / 확인 불가), 상태별 핀 색, 구글 지도 링크
- [x] 친구와 같이 보는 지도: 초대 링크(…?map=지도코드)로 같은 지도에 저장, 저장한 사람 표시, 같은 가게는 이유를 합침
- [x] Check 2단계: 가게 홈페이지 글과 저장 이유 대조, 홈페이지가 없으면 검색으로 보완
- [x] 안드로이드 공유 메뉴로 링크 받기 (유튜브, 인스타에서 공유 → PinCheck → 바로 분석). 웹은 주소 끝 ?url=링크 로 받음
- [ ] 디자인, 서버 배포, APK
