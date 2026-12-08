"""Explanations for the ranked recommendations: Claude when available, a template otherwise.

The LLM only writes prose about facts it is given (computed nutrition and matched rule ids).
It never chooses foods or numbers; the validator checks what it writes.
"""
from __future__ import annotations

import json
import logging
import os

log = logging.getLogger(__name__)

# Cheapest current model by default; override with AYURVEDAMITRA_MODEL.
MODEL = os.environ.get("AYURVEDAMITRA_MODEL", "claude-haiku-5-5")


def api_key() -> str | None:
    """The Claude key, read from AA_KEY (ANTHROPIC_API_KEY still works as a fallback)."""
    return os.environ.get("AA_KEY") or os.environ.get("ANTHROPIC_API_KEY") or None


def claude_client(timeout: float):
    """Anthropic client using AA_KEY when set; otherwise the SDK's own lookup (env token or `ant auth login`)."""
    import anthropic

    key = api_key()
    if key:
        return anthropic.Anthropic(api_key=key, timeout=timeout, max_retries=1)
    return anthropic.Anthropic(timeout=timeout, max_retries=1)


def cheap_request(**kwargs) -> dict:
    """Shared low-cost settings: no thinking, low effort, structured JSON output."""
    return {"model": MODEL, "thinking": {"type": "disabled"}, **kwargs}


def explain_with_llm() -> bool:
    """AI-written suggestion explanations are off unless AYURVEDAMITRA_LLM_EXPLAIN=1 (templates are free)."""
    return os.environ.get("AYURVEDAMITRA_LLM_EXPLAIN", "0") == "1"

SYSTEM = """You write short, friendly explanations for a personal Indian meal-suggestion app.
You are given the next meal slot, the user's remaining nutrition budget for the day and up to five
already-chosen dishes, each with computed nutrition and the Ayurvedic rules it matched (id + text).

For each dish write 2-3 plain sentences:
- say how it fits what the user has left for today, using only the numbers given;
- mention the matched Ayurvedic rules in your own words and list their ids in rule_ids;
- cite only rule ids listed for that dish. If none matched, say it is a nutrition-based pick.

This is general wellness information. Never diagnose, never claim a food treats, cures or prevents
any condition, never mention medicines or supplements, and never assess the user's dosha. The user's
Prakriti is self-reported: refer to it as "your self-reported Prakriti" if at all."""

OUTPUT_SCHEMA = {
    "type": "object",
    "properties": {
        "explanations": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "food_id": {"type": "string"},
                    "text": {"type": "string"},
                    "rule_ids": {"type": "array", "items": {"type": "string"}},
                },
                "required": ["food_id", "text", "rule_ids"],
                "additionalProperties": False,
            },
        }
    },
    "required": ["explanations"],
    "additionalProperties": False,
}


def template_explanation(item: dict, slot: str, slot_kcal_target: float) -> str:
    n = item["nutrition"]
    parts = [
        f"{item['name']} ({item['serving']}) gives about {n['kcal']:.0f} kcal and {n['protein_g']:.0f} g protein, "
        f"against roughly {slot_kcal_target:.0f} kcal left for {slot}."
    ]
    positive = [r for r in item["matched_rules"] if r["weight"] > 0]
    if positive:
        parts.append("Ayurvedic fit: " + " ".join(r["text"] for r in positive[:2]))
    else:
        parts.append("This is mainly a nutrition-based pick.")
    negative = [r for r in item["matched_rules"] if r["weight"] < 0]
    if negative:
        parts.append("Keep in mind: " + " ".join(r["text"] for r in negative[:2]))
    return " ".join(parts)


def llm_explanations(context: dict) -> dict[str, dict]:
    """Ask Claude for explanations. Returns {food_id: {text, rule_ids}}. Raises on any failure."""
    client = claude_client(timeout=45.0)
    response = client.messages.create(**cheap_request(
        max_tokens=1200,
        system=SYSTEM,
        output_config={"effort": "low", "format": {"type": "json_schema", "schema": OUTPUT_SCHEMA}},
        messages=[{"role": "user", "content": json.dumps(context, ensure_ascii=False)}],
    ))
    if response.stop_reason != "end_turn":
        raise RuntimeError(f"LLM stopped with {response.stop_reason}")
    text = next(b.text for b in response.content if b.type == "text")
    data = json.loads(text)
    return {e["food_id"]: e for e in data["explanations"]}
