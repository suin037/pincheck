# PinCheck

유튜브·인스타 여행 영상 링크 하나로 영상 속 가게와 **가고 싶은 이유**를 여행 지도에 담고(Pin),
출발 전에 그곳이 아직 그대로인지 한 번에 확인해 주는(Check) 서비스.

- 배포한 웹: https://pincheck-travel.netlify.app
- 안드로이드 앱(APK): https://github.com/suin037/pincheck/releases/latest/download/PinCheck.apk

```
pincheck/
├─ backend/    FastAPI 서버 (영상 분석, 핀 저장, 핀체크인)
├─ app/        Flutter 앱 (웹 + 안드로이드)
└─ analysis/   행동 기록(구글 시트) 분석
```

---

## 1. 바로 써 보기

| 기기 | 방법 |
|---|---|
| 컴퓨터·모든 폰 | 웹 주소를 연다. 설치 없이 그대로 쓸 수 있다 |
| 안드로이드 | 웹의 **안드로이드 앱 받기** 또는 위 APK 링크로 받아 설치한다 (처음 한 번 "출처를 알 수 없는 앱" 설치 허용). 설치하면 유튜브·인스타의 **공유 → PinCheck**로 바로 담을 수 있다 |
| 아이폰 | 사파리로 웹 주소를 열고 공유 → **홈 화면에 추가** |

## 2. 소스에서 실행하기

아래 순서대로 하면 배포한 웹과 같은 PinCheck가 내 컴퓨터에서 실행된다. 명령은 Windows(PowerShell)와 macOS(터미널)로 나눠 적었다.

### 준비물
- Python 3.11 이상
- Flutter SDK 3.50 이상, Chrome (`flutter doctor`에서 Flutter와 Chrome 항목이 체크되어 있으면 된다)
- API 키 4개

| 키 이름 | 넣는 곳 | 쓰는 곳 |
|---|---|---|
| `GEMINI_API_KEY` | `backend/.env` | 영상에서 가게와 이유 추출, 홈페이지 대조 |
| `GOOGLE_MAPS_API_KEY` | `backend/.env` | 가게 위치, 영업 상태, 영업 요일 (Places API) |
| `MAPS_WEB_KEY` | 웹 실행 명령의 `--dart-define=MAPS_KEY=` | 웹에서 지도 그리기 |
| `MAPS_ANDROID_KEY` | `app/android/local.properties` 맨 아래에 `MAPS_API_KEY=값` 한 줄 추가 | 안드로이드 앱에서 지도 그리기 (3장) |

`backend/.env.example`에 네 키의 자리가 모두 있다. 서버는 앞의 두 키만 읽고, 웹 지도 키는 웹 실행 명령에, 안드로이드 지도 키는 APK를 만들 때 옮겨 넣는다.

### 1) 내려받기
```bash
git clone https://github.com/suin037/pincheck.git
cd pincheck
```

### 2) 서버 켜기 (터미널 1, 계속 켜 둔다)
clone한 `pincheck` 폴더에서:

**Windows**
```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
notepad .env
```

**macOS**
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
open -e .env
```

열린 편집기에서 아래 두 줄에 키를 넣고 저장한다. 나머지 줄은 그대로 둔다.
```
GEMINI_API_KEY=여기에_GEMINI_API_KEY
GOOGLE_MAPS_API_KEY=여기에_GOOGLE_MAPS_API_KEY
```
서버 실행 (Windows, macOS 같음):
```bash
python -m uvicorn app.main:app --reload
```
`Application startup complete`가 나오면 성공. http://127.0.0.1:8000/docs 에서 FastAPI가 만들어 주는 API 목록을 볼 수 있다.

### 3) 앱 켜기 (터미널 2, 웹)
새 터미널을 열고 clone한 `pincheck` 폴더로 이동한 뒤 (Windows, macOS 같음):
```bash
cd app
flutter pub get
flutter run -d chrome --web-port 5000 --dart-define=MAPS_KEY=여기에_MAPS_WEB_KEY
```
Chrome이 열리고 온보딩이 나오면 성공. 포트는 꼭 **5000**으로 한다(웹 지도 키가 `http://localhost:5000`에서만 열리도록 제한되어 있다).

### 4) 작동 확인 순서
| # | 할 것 | 이렇게 되면 정상 |
|---|---|---|
| 1 | 온보딩 7장을 넘기고 **새 여행 지도 만들기** | 도시·날짜를 넣으면 지도 화면이 열린다 |
| 2 | 아래 패널의 **예시로 해 보기** → 오른쪽 아래 **+** → 링크 붙여넣기 → **가게 찾기** | 20초 안팎으로 찾은 가게 목록이 나온다 (같은 영상은 두 번째부터 바로 나온다) |
| 3 | 가게를 고르고 **담기** | 지도에 핀이 꽂히고 말풍선 안내가 이어진다 |
| 4 | 카드나 핀을 눌러 상세 보기 | 할 일, 영상 속 한마디, **영상 그 장면부터 보기**, **구글 지도에서 보기** |
| 5 | 위쪽 친구 초대 버튼 | 초대 링크가 복사된다. 다른 브라우저(시크릿 창)에서 열면 같은 지도가 보인다 |
| 6 | **핀체크인**: 담은 뒤 안내를 따라가면 마지막에 "지금 핀체크인하고 도장 받기"가 나온다. 안내를 건너뛰었다면 패널의 출발 카드에서 **날짜 바꾸기**로 핀체크인 날을 오늘로 정하면 버튼이 나온다 | 1분 안팎으로 가게마다 갈 수 있어요 / 확인 필요 / 아직 몰라요 도장이 찍힌다 |

### 참고
요청이 한꺼번에 몰리면 가게 찾기나 핀체크인이 잠깐 느려질 수 있다. 잠시 뒤 다시 누르면 된다.

### 테스트 (선택)
clone한 `pincheck` 폴더에서, 서버 가상환경을 켠 상태로:
```bash
cd backend
python -m pytest -q          # 외부 API 없이 전체 흐름: 지도 → 분석 → 후보 → 핀 → 핀체크인 (22개)
cd ../app
flutter test
```

---

## 3. 배포한 안드로이드 APK를 소스에서 만들기

위 1장의 APK는 아래 방법으로 만든 것이다. 2장의 준비물에 Android SDK(Android Studio)가 더 필요하다 (`flutter doctor`의 Android toolchain 항목).

1. `app/android/local.properties` 파일을 연다 (2장의 `flutter pub get` 뒤에 생긴다). `app` 폴더에서:

   **Windows**
   ```powershell
   notepad android\local.properties
   ```
   **macOS**
   ```bash
   open -e android/local.properties
   ```
   이미 있는 줄(`sdk.dir`, `flutter.sdk` 등)은 그대로 두고, **맨 아래에 한 줄을 추가**해 저장한다. 이 줄이 없으면 앱 지도가 빈 화면으로 나온다.
   ```
   MAPS_API_KEY=여기에_MAPS_ANDROID_KEY
   ```
   이름은 `MAPS_API_KEY`이고, 값에는 웹 키가 아닌 **`MAPS_ANDROID_KEY`**를 넣는다.
   이미 실행 중이었다면 키를 넣은 뒤 앱을 다시 빌드해야 반영된다 (`flutter run`을 끄고 다시 실행).
2. `app` 폴더에서 APK를 만든다. 배포본은 `API_URL`에 배포 서버 주소를 넣어 만들었다.
   ```bash
   flutter build apk --release --dart-define=API_URL=서버주소
   ```
   결과는 `app/build/app/outputs/flutter-apk/app-release.apk`. 배포본은 이 파일을 `PinCheck.apk`로 이름만 바꿔 GitHub Releases에 올렸다.

만든 앱을 2장에서 켠 내 컴퓨터 서버에 붙여 바로 실행해 볼 수도 있다 (Windows, macOS 같음).
- 에뮬레이터: `flutter run -d 기기ID --dart-define=API_URL=http://10.0.2.2:8000` (에뮬레이터에서 내 컴퓨터를 부르는 주소)
- USB로 연결한 폰: 폰과 컴퓨터를 같은 와이파이에 두고, 서버를 `python -m uvicorn app.main:app --host 0.0.0.0 --port 8000`으로 켠 뒤 `flutter run -d 기기ID --dart-define=API_URL=http://컴퓨터IP:8000`

---

## 4. 키를 직접 만들 때

| 키 | 발급처 | 설정 |
|---|---|---|
| Gemini | Google AI Studio (aistudio.google.com) → API keys | 결제 연결 (요청 한도 확보) |
| 서버용 지도 | Google Cloud 콘솔 → 사용자 인증 정보 | Places API (New) 사용 설정 |
| 웹 지도 | Google Cloud 콘솔 → 사용자 인증 정보 | Maps JavaScript API만, 웹사이트 제한 `http://localhost:5000/*`와 배포 주소 |
| 안드로이드 지도 | Google Cloud 콘솔 → 사용자 인증 정보 | Maps SDK for Android, 패키지 `com.suin.pincheck` |

키는 저장소에 올리지 않는다 (`.env`, `app/android/local.properties`는 `.gitignore`에 있다).

## 5. 배포 구성

| 부분 | 방법 |
|---|---|
| 서버 | 노트북에서 uvicorn + ngrok 고정 주소 |
| 웹 | `flutter build web --release --dart-define=API_URL=서버주소 --dart-define=MAPS_KEY=... --dart-define=LOG_URL=...` → `app/build/web`을 Netlify에 올림 |
| 안드로이드 | `app/android/local.properties`에 `MAPS_API_KEY=안드로이드지도키` 후 `flutter build apk --release --dart-define=API_URL=서버주소 --dart-define=LOG_URL=... --dart-define=WEB_URL=https://pincheck-travel.netlify.app` → GitHub Releases |
| 행동 기록 | 구글 시트 + Apps Script 웹앱 (`app_events`, `app_signup` 탭). `LOG_URL`을 안 넣으면 기록하지 않는다 |

| `--dart-define` | 기본값 | 설명 |
|---|---|---|
| `API_URL` | `http://127.0.0.1:8000` | 서버 주소 |
| `MAPS_KEY` | 없음 | 웹 지도 키 |
| `LOG_URL` | 없음 | 행동 기록을 보낼 Apps Script 주소 |
| `WEB_URL` | 없음 | 앱에서 만든 초대 링크가 열 웹 주소 |
| `APK_URL` | GitHub Releases | 웹의 "안드로이드 앱 받기" 버튼 주소 |

## 6. 어떻게 동작하나

**Pin (영상 → 지도)**
1. 유튜브는 자막과 영상을, 인스타는 캡션을 가져온다 (yt-dlp, youtube-transcript-api).
2. Gemini가 가게 후보, 할 일(예: 인생 텐동 먹기), 영상 속 한마디, 나온 시간을 뽑는다.
3. 이름을 못 찾은 후보만 그 장면 앞뒤를 다시 보여 주고 화면 자막·간판에서 이름을 읽는다.
4. Places API (New)로 실제 가게와 위치를 찾는다. 같은 영상은 이전 결과를 바로 돌려준다.

**Check (핀체크인)**
1. 영업 상태: 폐업이면 갈 수 없음, 임시 휴업이면 확인 필요.
2. 정기 휴무: 영업 요일과 **여행 기간**을 맞춰 "여행 중 12/14(월)은 쉬어요."처럼 알려 준다. 기간 내내 쉬면 확인 필요.
3. 가고 싶은 이유: 가게 홈페이지 글을 Gemini가 저장한 할 일과 대조하고, 홈페이지가 없으면 구글 검색으로 공식 SNS·예약 사이트를 본다. 할 일까지 확인된 곳만 "지금 영업 중이고, '할 일'도 할 수 있어요."라고 표시한다.

## 7. API

| 요청 | 설명 |
|---|---|
| `POST /maps` | 여행 지도 만들기 (이름, 도시, 출발일, 돌아오는 날) |
| `GET /maps/{map_id}`, `PATCH /maps/{map_id}` | 지도 보기, 여행 기간·핀체크인 날 바꾸기 |
| `POST /maps/{map_id}/analyze` `{"url"}` | 영상 분석 시작 → job |
| `GET /jobs/{job_id}` | 분석 결과 (후보, 할 일, 영상 속 시간, 위치) |
| `POST /maps/{map_id}/pins` `{"job_id", "cids", "by"}` | 고른 후보를 지도에 담기 |
| `GET /maps/{map_id}/pins` | 지도에 담긴 곳 |
| `DELETE /maps/{map_id}/pins/{pin_id}` | 지도에서 빼기 |
| `POST /maps/{map_id}/check` | 핀체크인 |
