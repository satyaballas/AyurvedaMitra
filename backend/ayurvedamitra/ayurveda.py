"""Ayurveda rule retrieval and matching over the structured rule base."""
from __future__ import annotations

from datetime import datetime, timedelta

from .catalogue import load_foods, load_rules
from .schemas import MealEntry, Profile, RuleRef, Slot

# Approximate Gregorian mapping of the six ritus (two months each).
_RITU_BY_MONTH = {
    1: "shishira", 2: "shishira", 3: "vasanta", 4: "vasanta", 5: "grishma", 6: "grishma",
    7: "varsha", 8: "varsha", 9: "sharad", 10: "sharad", 11: "hemanta", 12: "hemanta",
}


def season_of(t: datetime) -> str:
    return _RITU_BY_MONTH[t.month]


def _applies(rule: dict, profile: Profile, slot: Slot, season: str) -> bool:
    cond = rule.get("applies_when", {})
    if "prakriti" in cond and not set(cond["prakriti"]) & set(profile.prakriti):
        return False
    if "slots" in cond and slot not in cond["slots"]:
        return False
    if "seasons" in cond and season not in cond["seasons"]:
        return False
    return True


def retrieve_rules(profile: Profile, slot: Slot, season: str) -> list[dict]:
    """Scoring rules relevant to this user, meal slot and season."""
    return [r for r in load_rules() if r["effect"] == "score" and _applies(r, profile, slot, season)]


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
