# Gemini 응답이 왜 느린지 확인 (재시도 끄고 모델별로 짧은 요청 시간 재기)
# python check_speed.py
# python check_speed.py gemini-3.8-flash gemini-3.5-flash-lite
import sys
import time

from google import genai
from google.genai import types

from app import config

models = sys.argv[1:] or [config.GEMINI_MODEL]
client = genai.Client(
    api_key=config.GEMINI_API_KEY,
    http_options=types.HttpOptions(retry_options=types.HttpRetryOptions(attempts=1), timeout=120_000),
)

for model in models:
    for level in ["MINIMAL", "LOW"]:
        t = time.time()
        try:
            r = client.models.generate_content(
                model=model,
                contents="'안녕'이라고만 답해.",
                config=types.GenerateContentConfig(thinking_config=types.ThinkingConfig(thinking_level=level)),
            )
            print(f"{model} / {level}: {time.time() - t:.1f}초 → {r.text.strip()[:20]}")
        except Exception as e:
            print(f"{model} / {level}: {time.time() - t:.1f}초 → 오류 {str(e)[:200]}")
