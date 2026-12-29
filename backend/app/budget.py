from datetime import date

from . import config, db


class BudgetExceeded(Exception):
    pass


def spent_usd() -> float:
    # 달마다 무료 범위를 넘은 만큼만 요금으로 계산해서 모두 더함
    total = 0.0
    for r in db.usage_rows():
        over = max(0, r["count"] - config.PLACES_FREE_PER_MONTH)
        total += over * config.PLACES_PRICE.get(r["kind"], 0) / 1000
    return round(total, 2)


def check(kind: str) -> None:
    if spent_usd() >= config.PLACES_BUDGET_USD:
        raise BudgetExceeded("지금은 지도 확인이 잠시 멈춰 있어요. 나중에 다시 해 주세요.")


def record(kind: str) -> None:
    db.add_usage(date.today().strftime("%Y-%m"), kind)


def report() -> str:
    lines = [f"{r['month']} {r['kind']}: {r['count']}건" for r in db.usage_rows()]
    lines.append(f"예상 요금(무료 범위 제외): ${spent_usd()} / 한도 ${config.PLACES_BUDGET_USD}")
    return "\n".join(lines)


if __name__ == "__main__":
    # VM에서 확인: cd ~/pincheck/backend && .venv/bin/python -m app.budget
    db.init()
    print(report())
