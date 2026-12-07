"""Hard constraints: allergies, dietary restrictions and disliked foods. Enforced in code, never by the LLM."""
from __future__ import annotations

from .schemas import Profile

# Markers in food["contains"] that each diet forbids.
DIET_FORBIDS: dict[str, set[str]] = {
    "none": set(),
    "vegetarian": {"meat", "fish", "egg"},
    "eggetarian": {"meat", "fish"},
    "vegan": {"meat", "fish", "egg", "dairy", "honey"},
    "jain": {"meat", "fish", "egg", "onion_garlic", "root_veg", "honey"},
}


def violation(food: dict, profile: Profile) -> str | None:
    """Return a reason if the food breaks a hard constraint, else None."""
    allergens = set(food.get("allergens", [])) & {a.lower() for a in profile.allergies}
    if allergens:
        return f"contains allergen(s): {', '.join(sorted(allergens))}"
    forbidden = set(food.get("contains", [])) & DIET_FORBIDS[profile.diet]
    if forbidden:
        return f"not {profile.diet}: contains {', '.join(sorted(forbidden))}"
    if food["id"] in profile.avoid_foods:
        return "on your avoid list"
    return None
