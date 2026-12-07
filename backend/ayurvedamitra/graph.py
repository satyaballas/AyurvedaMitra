"""LangGraph pipeline: orchestrator -> nutrition -> ayurveda -> recommender -> explainer -> validator."""
from __future__ import annotations

import logging
import os
from datetime import datetime
from typing import Any, TypedDict

from langgraph.graph import END, StateGraph

from . import ayurveda, nutrition
from .catalogue import load_foods
from .constraints import violation
from .explainer import explain_with_llm, llm_explanations, template_explanation
from .schemas import MealEntry, Profile
from .validator import validate

log = logging.getLogger(__name__)

W_NUTRITION, W_PROTEIN, W_AYURVEDA, W_REPEAT = 2.0, 1.0, 1.0, -1.0


class State(TypedDict, total=False):
    profile: Profile
    meals_today: list[MealEntry]
    now: datetime
    top_k: int
    use_llm: bool
    slot: str
    season: str
    consumed: dict
    targets: dict
    remaining: dict
    slot_kcal_target: float
    slot_protein_target: float
    triguna_today: dict
    rules: list[dict]
    recommendations: list[dict]
    excluded: list[dict]
    validation_issues: list[str]
    trace: list[str]


def _trace(state: State, msg: str) -> list[str]:
    return [*state.get("trace", []), msg]


def orchestrator(state: State) -> dict[str, Any]:
    slot = nutrition.next_slot(state["now"], state["meals_today"])
    season = ayurveda.season_of(state["now"])
    return {"slot": slot, "season": season,
            "trace": _trace(state, f"orchestrator: next slot={slot}, season={season}")}


def nutrition_tool(state: State) -> dict[str, Any]:
    consumed = nutrition.totals(state["meals_today"])
    targets = nutrition.daily_targets(state["profile"])
    rem = nutrition.remaining(targets, consumed)
    share = nutrition.slot_share_of_remaining(state["slot"])
    # Share of what is left today, capped at 1.25x the slot's usual share so a late snack never becomes a feast.
    cap = 1.25 * nutrition.SLOT_SHARE[state["slot"]]
    slot_kcal = max(min(rem.kcal * share, cap * targets.kcal), 100.0)
    slot_protein = max(min(rem.protein_g * share, cap * targets.protein_g), 5.0)
    return {
        "consumed": consumed.model_dump(), "targets": targets.model_dump(), "remaining": rem.model_dump(),
        "slot_kcal_target": round(slot_kcal), "slot_protein_target": round(slot_protein, 1),
        "trace": _trace(state, f"nutrition: consumed {consumed.kcal:.0f} kcal, "
                               f"remaining {rem.kcal:.0f} kcal, slot target {slot_kcal:.0f} kcal"),
    }


def ayurveda_retrieval(state: State) -> dict[str, Any]:
    balance = ayurveda.triguna_balance(state["meals_today"])
    rules = ayurveda.retrieve_rules(state["profile"], state["slot"], state["season"], balance.lean)
    return {"rules": rules, "triguna_today": balance.model_dump(),
            "trace": _trace(state, f"ayurveda: today leans {balance.lean}; "
                                   f"{len(rules)} rules apply ({', '.join(r['id'] for r in rules)})")}


def recommender(state: State) -> dict[str, Any]:
    foods = load_foods()
    eaten = {m.food_id for m in state["meals_today"]}
    excluded, scored = [], []
    for food in foods.values():
        if state["slot"] not in food["slots"]:
            continue
        if reason := violation(food, state["profile"]):
            excluded.append({"food_id": food["id"], "reason": reason})
            continue
        if rule := ayurveda.viruddha_conflict(food, state["meals_today"], state["now"]):
            excluded.append({"food_id": food["id"], "reason": f"viruddha ahara ({rule['id']}): {rule['text']}"})
            continue
        n = nutrition.food_nutrients(food)
        target = state["slot_kcal_target"]
        fit = max(0.0, 1 - abs(n.kcal - target) / target)
        protein = min(1.0, n.protein_g / state["slot_protein_target"])
        matched = [r for r in state["rules"] if ayurveda.matches(r, food)]
        ayur = sum(r["weight"] for r in matched)
        repeat = 1.0 if food["id"] in eaten else 0.0
        parts = {
            "nutrition_fit": round(W_NUTRITION * fit, 2),
            "protein": round(W_PROTEIN * protein, 2),
            "ayurveda": round(W_AYURVEDA * ayur, 2),
            "already_eaten_today": round(W_REPEAT * repeat, 2),
        }
        scored.append({
            "food_id": food["id"], "name": food["name"], "serving": food["serving"],
            "nutrition": n.model_dump(), "nutrition_source": food["nutrition_source"],
            "score": round(sum(parts.values()), 2), "score_parts": parts,
            "matched_rules": [ayurveda.to_ref(r).model_dump() for r in matched],
            "triguna": food["ayurveda"]["triguna"], "triguna_reason": food["ayurveda"]["triguna_reason"],
        })
    scored.sort(key=lambda x: x["score"], reverse=True)
    top = scored[: state["top_k"]]
    return {"recommendations": top, "excluded": excluded,
            "trace": _trace(state, f"recommender: {len(scored)} candidates, {len(excluded)} excluded by hard constraints, "
                                   f"top: {', '.join(t['food_id'] for t in top)}")}


def explainer(state: State) -> dict[str, Any]:
    recs = state["recommendations"]
    for r in recs:
        r["explanation"] = template_explanation(r, state["slot"], state["slot_kcal_target"])
        r["explanation_source"] = "template"
        r["cited_rule_ids"] = []
    note = "explainer: template"
    if state.get("use_llm", True) and recs and explain_with_llm() and os.environ.get("AYURVEDAMITRA_USE_LLM", "1") != "0":
        context = {
            "slot": state["slot"], "season": state["season"],
            "self_reported_prakriti": state["profile"].prakriti, "goal": state["profile"].goal,
            "consumed_today": state["consumed"], "remaining_today": state["remaining"],
            "slot_kcal_target": state["slot_kcal_target"],
            "dishes": [{"food_id": r["food_id"], "name": r["name"], "serving": r["serving"], "nutrition": r["nutrition"],
                        "matched_rules": [{"id": m["id"], "text": m["text"], "weight": m["weight"]} for m in r["matched_rules"]]}
                       for r in recs],
        }
        try:
            out = llm_explanations(context)
            for r in recs:
                if e := out.get(r["food_id"]):
                    r["explanation"], r["explanation_source"], r["cited_rule_ids"] = e["text"], "llm", e["rule_ids"]
            note = f"explainer: LLM ({sum(r['explanation_source'] == 'llm' for r in recs)}/{len(recs)})"
        except Exception as exc:  # no key, network, refusal: keep the template
            log.warning("LLM explanation failed, using template: %s", exc)
            note = f"explainer: template (LLM unavailable: {type(exc).__name__})"
    return {"recommendations": recs, "trace": _trace(state, note)}


def validator(state: State) -> dict[str, Any]:
    kept, issues = validate(state)
    return {"recommendations": kept, "validation_issues": issues,
            "trace": _trace(state, f"validator: {len(kept)} passed, {len(issues)} issue(s)")}


def build_graph():
    g = StateGraph(State)
    for name, fn in [("orchestrator", orchestrator), ("nutrition", nutrition_tool), ("ayurveda", ayurveda_retrieval),
                     ("recommender", recommender), ("explainer", explainer), ("validator", validator)]:
        g.add_node(name, fn)
    g.set_entry_point("orchestrator")
    g.add_edge("orchestrator", "nutrition")
    g.add_edge("nutrition", "ayurveda")
    g.add_edge("ayurveda", "recommender")
    g.add_edge("recommender", "explainer")
    g.add_edge("explainer", "validator")
    g.add_edge("validator", END)
    return g.compile()


GRAPH = build_graph()
