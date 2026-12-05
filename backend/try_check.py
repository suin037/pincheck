# 서버 없이 지도 하나를 출발 전 확인해 보기
# python try_check.py 지도id
import sys
import time

from app import check

t0 = time.time()
results = check.check_map(sys.argv[1])
print(f"{len(results)}곳 확인 {time.time() - t0:.1f}초\n")
for r in results:
    rc = r.get("reason_check") or {}
    print(f"[{r['status']}] {r['name']}")
    if r.get("reason"):
        print(f"    {r['reason']}")
    if rc:
        print(f"    방법: {rc.get('method')} | 판단: {rc.get('verdict')} | 근거: {rc.get('quote')}")
    print(f"    출처: {r.get('source')}")
