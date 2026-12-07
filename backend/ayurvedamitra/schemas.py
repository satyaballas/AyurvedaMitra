"""Request/response models shared by the API and the agent graph."""
from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

Slot = Literal["breakfast", "lunch", "snack", "dinner"]
Dosha = Literal["vata", "pitta", "kapha"]
Diet = Literal["none", "vegetarian", "eggetarian", "vegan", "jain"]
Goal = Literal["general_wellness", "maintain", "lose", "gain"]

ALLERGENS = ["dairy", "gluten", "peanut", "tree_nut", "sesame", "soy", "egg", "fish", "shellfish", "mustard"]


class Profile(BaseModel):
    name: str = ""
    goal: Goal = "general_wellness"
    daily_kcal_target: int = Field(2000, ge=800, le=5000)
    protein_g_target: int = Field(60, ge=10, le=300)
    allergies: list[str] = Field(default_factory=list, description=f"Any of {ALLERGENS}")
    diet: Diet = "none"
    avoid_foods: list[str] = Field(default_factory=list, description="Food ids the user does not want")
    prakriti: list[Dosha] = Field(default_factory=list, description="Self-reported, not assessed")


class MealEntry(BaseModel):
    food_id: str
    servings: float = Field(1.0, gt=0, le=10)
    eaten_at: datetime
    slot: Slot | None = Field(None, description="Meal slot chosen when logging; defaults from eaten_at")


class Nutrients(BaseModel):
    kcal: float = 0
    protein_g: float = 0
    carbs_g: float = 0
    fat_g: float = 0
    fiber_g: float = 0


class TotalsRequest(BaseModel):
    meals: list[MealEntry]


class RecommendRequest(BaseModel):
    profile: Profile
    meals_today: list[MealEntry] = Field(default_factory=list)
    now: datetime
    top_k: int = Field(3, ge=1, le=5)
    use_llm: bool = True


class RuleRef(BaseModel):
    id: str
    text: str
    source: str
    weight: float
    review_status: str


class Recommendation(BaseModel):
    food_id: str
    name: str
    serving: str
    nutrition: Nutrients
    nutrition_source: str
    score: float
    score_parts: dict[str, float]
    matched_rules: list[RuleRef]
    explanation: str
    explanation_source: Literal["llm", "template"]


class Excluded(BaseModel):
    food_id: str
    reason: str


class ValidationReport(BaseModel):
    passed: bool
    issues: list[str]


class RecommendResponse(BaseModel):
    slot: Slot
    season: str
    consumed: Nutrients
    targets: Nutrients
    remaining: Nutrients
    slot_kcal_target: float
    recommendations: list[Recommendation]
    excluded_count: int
    excluded_sample: list[Excluded]
    validation: ValidationReport
    trace: list[str]
    disclaimer: str
