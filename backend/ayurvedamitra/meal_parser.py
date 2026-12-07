"""Turn a typed meal description or a food photo into catalogue items (Claude), then check the result in code.

Catalogue matches use catalogue nutrition. Dishes outside the catalogue get a Claude estimate that is
labelled 'ai-estimate' and sanity-checked here; the app shows it as unverified and lets the user edit it.
When no Claude credentials are available the app falls back to its own offline fuzzy matcher.
"""
from __future__ import annotations

import json
import os
from pathlib import Path

from .catalogue import load_foods
from .explainer import MODEL, cheap_request
from .schemas import CustomFood, ParsedItem, ParseResponse

SYSTEM = """You identify what someone ate, for an Indian meal-logging app.
You get a catalogue of dishes (id, name, aliases, one serving). Return every distinct dish or drink.

For each item:
- catalogue_id: the catalogue id if the dish is the same dish or a close everyday variant; "" if it is not in the catalogue.
- servings: amount eaten in units of THAT catalogue item's serving. Example: catalogue serving "2 chapatis" and the
  person ate 4 rotis -> 2. If no amount is given assume 1. For items outside the catalogue, servings is 1 and the
  estimate describes the whole amount eaten.
- confidence: high, medium or low.
- estimate: only for items not in the catalogue (otherwise all zeros and empty strings): a typical home-style Indian
  portion with name, serving description, kcal, protein_g, carbs_g, fat_g, fiber_g. Be realistic and conservative.
  Also triguna, the traditional class (Bhagavad Gita 17.8-10 reading): sattvic = fresh, mild, simple vegetarian;
  rajasic = very spicy, sour, salty, onion-garlic, fermented, stimulants like tea or coffee;
  tamasic = deep-fried, stale or reheated, meat, fish, egg, alcohol, heavily processed.
- emoji: one emoji that looks like the dish.
- text: the words (or what you see) that this item came from.

Do not add foods that are not mentioned or visible. If a photo shows no food, return no items and say so in notes."""

_EST = {
    "type": "object",
    "properties": {
        "name": {"type": "string"}, "serving": {"type": "string"}, "kcal": {"type": "number"},
        "protein_g": {"type": "number"}, "carbs_g": {"type": "number"}, "fat_g": {"type": "number"},
        "fiber_g": {"type": "number"},
        "triguna": {"type": "string", "enum": ["sattvic", "rajasic", "tamasic"]},
    },
    "required": ["name", "serving", "kcal", "protein_g", "carbs_g", "fat_g", "fiber_g", "triguna"],
    "additionalProperties": False,
}
SCHEMA = {
    "type": "object",
    "properties": {
        "items": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "text": {"type": "string"},
                    "catalogue_id": {"type": "string"},
                    "servings": {"type": "number"},
                    "confidence": {"type": "string", "enum": ["high", "medium", "low"]},
                    "estimate": _EST,
                    "emoji": {"type": "string"},
                },
                "required": ["text", "catalogue_id", "servings", "confidence", "estimate", "emoji"],
                "additionalProperties": False,
            },
        },
        "notes": {"type": "string"},
    },
    "required": ["items", "notes"],
    "additionalProperties": False,
}


class LLMUnavailable(RuntimeError):
    pass


def llm_available() -> bool:
    """Credentials the Anthropic SDK would pick up: an env key/token or an `ant auth login` profile."""
    if os.environ.get("AYURVEDAMITRA_USE_LLM", "1") == "0":
        return False
    if os.environ.get("ANTHROPIC_API_KEY") or os.environ.get("ANTHROPIC_AUTH_TOKEN"):
        return True
    return (Path.home() / ".config" / "anthropic").is_dir()


def _catalogue_text() -> str:
    return "\n".join(
        f"{f['id']} | {f['name']} | {', '.join(f['aliases'])} | {f['serving']}" for f in load_foods().values()
    )


def _call(content: list[dict]) -> dict:
    if not llm_available():
        raise LLMUnavailable("No Claude credentials on the server")
    import anthropic

    client = anthropic.Anthropic(timeout=60.0, max_retries=1)
    response = client.messages.create(**cheap_request(
        max_tokens=1500,
        system=[{"type": "text", "text": SYSTEM},
                {"type": "text", "text": "Catalogue (id | name | aliases | one serving):\n" + _catalogue_text(),
                 "cache_control": {"type": "ephemeral"}}],
        output_config={"effort": "low", "format": {"type": "json_schema", "schema": SCHEMA}},
        messages=[{"role": "user", "content": content}],
    ))
    if response.stop_reason != "end_turn":
        raise RuntimeError(f"Model stopped with {response.stop_reason}")
    return json.loads(next(b.text for b in response.content if b.type == "text"))


def check_estimate(est: dict) -> list[str]:
    """Deterministic sanity checks on an AI nutrition estimate."""
    warnings = []
    kcal = est["kcal"]
    if not 0 < kcal <= 2500:
        warnings.append(f"implausible energy {kcal:.0f} kcal")
    if any(est[k] < 0 for k in ("protein_g", "carbs_g", "fat_g", "fiber_g")):
        warnings.append("negative nutrient value")
    from_macros = 4 * est["protein_g"] + 4 * est["carbs_g"] + 9 * est["fat_g"]
    if kcal > 0 and abs(from_macros - kcal) > 0.35 * kcal + 30:
        warnings.append(f"kcal ({kcal:.0f}) does not match macros (~{from_macros:.0f})")
    return warnings


def validate(raw: dict) -> ParseResponse:
    foods = load_foods()
    items = []
    for it in raw.get("items", [])[:15]:
        servings = min(max(float(it.get("servings") or 1), 0.25), 10)
        fid = (it.get("catalogue_id") or "").strip()
        if fid in foods:
            items.append(ParsedItem(text=it["text"], food_id=fid, servings=round(servings * 4) / 4,
                                    confidence=it["confidence"], kind="catalogue",
                                    emoji=foods[fid].get("emoji", it.get("emoji") or "🍽️")))
            continue
        est = it["estimate"]
        warnings = (["model named an unknown catalogue id; treated as a new dish"] if fid else []) + check_estimate(est)
        clamp = lambda v, hi: round(min(max(float(v), 0), hi), 1)  # noqa: E731
        custom = CustomFood(
            name=(est.get("name") or it["text"]).strip()[:80] or "Unknown dish",
            serving=(est.get("serving") or "1 serving")[:80],
            kcal=clamp(est["kcal"], 3000), protein_g=clamp(est["protein_g"], 300), carbs_g=clamp(est["carbs_g"], 500),
            fat_g=clamp(est["fat_g"], 300), fiber_g=clamp(est["fiber_g"], 100), nutrition_source="ai-estimate",
            triguna=est.get("triguna") if est.get("triguna") in ("sattvic", "rajasic", "tamasic") else None,
        )
        items.append(ParsedItem(text=it["text"], food_id=None, servings=1, confidence=it["confidence"],
                                kind="ai-estimate", custom=custom, emoji=it.get("emoji") or "🍽️",
                                warnings=warnings))
    return ParseResponse(items=items, source="llm", notes=raw.get("notes", "")[:500])


def parse_text(text: str) -> ParseResponse:
    return validate(_call([{"type": "text", "text": f"What I ate: {text}"}]))


def parse_photo(image_b64: str, media_type: str, note: str = "") -> ParseResponse:
    content = [
        {"type": "image", "source": {"type": "base64", "media_type": media_type, "data": image_b64}},
        {"type": "text", "text": "This is a photo of what I ate." + (f" Note: {note}" if note else "")},
    ]
    return validate(_call(content))
