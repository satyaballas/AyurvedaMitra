"""Deterministic validator: re-checks hard constraints and the LLM's explanations before anything is returned."""
from __future__ import annotations

import re

from .ayurveda import viruddha_conflict
from .catalogue import load_foods
from .constraints import violation

# Words that would turn wellness text into a medical claim.
BANNED = re.compile(
    r"\b(cure[sd]?|curing|treat(s|ed|ing|ment)?|heal(s|ed|ing)?|diagnos\w*|disease\w*|prevent(s|ed|ing)?|"
    r"medicin\w*|medication\w*|prescri\w*|therap\w*|supplement\w*|detox\w*|imbalance\w*)\b",
    re.IGNORECASE,
)
KCAL = re.compile(r"(\d[\d,]*(?:\.\d+)?)\s*kcal", re.IGNORECASE)


def check_text(text: str, allowed_numbers: set[int]) -> list[str]:
    issues = []
    if m := BANNED.search(text):
        issues.append(f"medical-claim word '{m.group(0)}'")
    for m in KCAL.finditer(text):
        value = round(float(m.group(1).replace(",", "")))
        if not any(abs(value - a) <= max(5, 0.05 * a) for a in allowed_numbers):
            issues.append(f"kcal figure {value} not in computed values")
    return issues


def validate(state: dict) -> tuple[list[dict], list[str]]:
    """Return (recommendations that pass, issues found). Bad explanations are replaced by the template."""
    from .explainer import template_explanation

    foods = load_foods()
    profile, meals, now = state["profile"], state["meals_today"], state["now"]
    issues: list[str] = []
    kept = []
    for item in state["recommendations"]:
        food = foods[item["food_id"]]
        if reason := violation(food, profile):
            issues.append(f"{item['food_id']} removed: {reason}")
            continue
        if rule := viruddha_conflict(food, meals, now):
            issues.append(f"{item['food_id']} removed: viruddha {rule['id']}")
            continue
        if item["explanation_source"] == "llm":
            allowed_rule_ids = {r["id"] for r in item["matched_rules"]}
            bad = [rid for rid in item.get("cited_rule_ids", []) if rid not in allowed_rule_ids]
            text_issues = check_text(
                item["explanation"],
                {round(item["nutrition"]["kcal"]), round(state["slot_kcal_target"]), round(state["remaining"]["kcal"]),
                 round(state["consumed"]["kcal"]), round(state["targets"]["kcal"])},
            )
            if bad:
                text_issues.append(f"cites rules not matched: {bad}")
            if text_issues:
                issues.append(f"{item['food_id']} explanation replaced: {'; '.join(text_issues)}")
                item["explanation"] = template_explanation(item, state["slot"], state["slot_kcal_target"])
                item["explanation_source"] = "template"
        kept.append(item)
    return kept, issues
