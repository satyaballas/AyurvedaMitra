"""Ayurveda rule retrieval and matching over the structured rule base."""
from __future__ import annotations

from datetime import datetime, timedelta

from .catalogue import load_foods, load_rules
from .schemas import MealEntry, Profile, RuleRef, Slot, TrigunaBalance

# Approximate Gregorian mapping of the six ritus (two months each).
_RITU_BY_MONTH = {
    1: "shishira", 2: "shishira", 3: "vasanta", 4: "vasanta", 5: "grishma", 6: "grishma",
    7: "varsha", 8: "varsha", 9: "sharad", 10: "sharad", 11: "hemanta", 12: "hemanta",
}


def season_of(t: datetime) -> str:
    return _RITU_BY_MONTH[t.month]


def _applies(rule: dict, profile: Profile, slot: Slot, season: str, day_lean: str = "none") -> bool:
    cond = rule.get("applies_when", {})
    if "prakriti" in cond and not set(cond["prakriti"]) & set(profile.prakriti):
        return False
    if "slots" in cond and slot not in cond["slots"]:
        return False
    if "seasons" in cond and season not in cond["seasons"]:
        return False
    if "day_leans" in cond and day_lean not in cond["day_leans"]:
        return False
    return True


def retrieve_rules(profile: Profile, slot: Slot, season: str, day_lean: str = "none") -> list[dict]:
    """Scoring rules relevant to this user, meal slot, season and today's triguna balance."""
    return [r for r in load_rules() if r["effect"] == "score" and _applies(r, profile, slot, season, day_lean)]


# A day counts as balanced when at least half its energy is sattvic and under a quarter is tamasic.
SATTVIC_MIN, TAMASIC_MAX = 0.5, 0.25


def triguna_balance(meals: list[MealEntry]) -> TrigunaBalance:
    """Energy-weighted triguna mix of what was eaten, and what the next meal should lean toward."""
    foods = load_foods()
    kcal = {"sattvic": 0.0, "rajasic": 0.0, "tamasic": 0.0, "unknown": 0.0}
    for m in meals:
        if m.food_id in foods:
            f = foods[m.food_id]
            kcal[f["ayurveda"]["triguna"]] += f["kcal"] * m.servings
        elif m.custom:
            kcal[m.custom.triguna or "unknown"] += m.custom.kcal * m.servings
    total = sum(kcal.values())
    shares = {k: round(v / total, 3) if total else 0.0 for k, v in kcal.items()}
    known = total - kcal["unknown"]
    if known <= 0:
        return TrigunaBalance(**shares, lean="none", status="Nothing added yet today.",
                              next_meal_aim="Start with something calming (sattvic): fresh, simple and lightly spiced.")
    s, r, t = (kcal[k] / known for k in ("sattvic", "rajasic", "tamasic"))
    if s >= SATTVIC_MIN and t < TAMASIC_MAX:
        return TrigunaBalance(**shares, lean="sattvic", status=f"Nicely balanced: {s:.0%} of today's food was calming (sattvic).",
                              next_meal_aim="Keep it calming and fresh. A little spicy food is fine.")
    if t >= TAMASIC_MAX:
        return TrigunaBalance(**shares, lean="tamasic", status=f"Today has been heavy (tamasic): {t:.0%} was fried, heavy or meat-based.",
                              next_meal_aim="Eat light next: fresh, warm, simple food. Skip fried and heavy dishes.")
    return TrigunaBalance(**shares, lean="rajasic", status=f"Today has been stimulating (rajasic): {r:.0%} was spicy, sour or strong.",
                          next_meal_aim="Pick something calming next: mild and fresh, with less spice, onion and garlic.")


def viruddha_rules() -> list[dict]:
    return [r for r in load_rules() if r["type"] == "viruddha"]


def matches(rule: dict, food: dict) -> bool:
    m, a = rule.get("match", {}), food["ayurveda"]
    if "virya" in m and a["virya"] != m["virya"]:
        return False
    if "guna_any" in m and not set(m["guna_any"]) & set(a["guna"]):
        return False
    if "rasa_any" in m and not set(m["rasa_any"]) & set(a["rasa"]):
        return False
    if "tags_any" in m and not set(m["tags_any"]) & set(a["tags"]):
        return False
    if "triguna" in m and a.get("triguna") != m["triguna"]:
        return False
    return True


def to_ref(rule: dict) -> RuleRef:
    return RuleRef(
        id=rule["id"], text=rule["text"], source=rule["source"], weight=rule["weight"],
        review_status=rule["review_status"],
    )


def viruddha_conflict(food: dict, meals_today: list[MealEntry], now: datetime) -> dict | None:
    """Return the viruddha rule this food would break with a recently eaten food, if any."""
    foods = load_foods()
    tags = set(food["ayurveda"]["tags"])
    for rule in viruddha_rules():
        a, b = set(rule["pair"]["a_tags_any"]), set(rule["pair"]["b_tags_any"])
        window = timedelta(hours=rule["window_hours"])
        for m in meals_today:
            if abs(now - m.eaten_at) > window:
                continue
            if m.food_id not in foods:  # custom dish: no Ayurvedic attributes to check
                continue
            eaten_tags = set(foods[m.food_id]["ayurveda"]["tags"])
            if (tags & a and eaten_tags & b) or (tags & b and eaten_tags & a):
                return rule
    return None
