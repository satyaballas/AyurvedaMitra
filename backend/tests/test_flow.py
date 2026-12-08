import os

os.environ["AYURVEDAMITRA_USE_LLM"] = "0"

from fastapi.testclient import TestClient  # noqa: E402

from ayurvedamitra.main import app  # noqa: E402
from ayurvedamitra.schemas import Profile  # noqa: E402
from ayurvedamitra.validator import check_text, validate  # noqa: E402

PROFILE = {"daily_kcal_target": 2000, "protein_g_target": 60, "prakriti": ["pitta"]}


def _client():
    return TestClient(app)


def test_totals_are_deterministic():
    with _client() as c:
        r = c.post("/nutrition/totals", json={"meals": [
            {"food_id": "idli", "servings": 2, "eaten_at": "2026-12-07T08:00:00"},
            {"food_id": "sambar", "servings": 1, "eaten_at": "2026-12-07T08:00:00"},
        ]})
    assert r.status_code == 200
    assert r.json()["kcal"] == 440.0  # 2 x 150 + 140


def test_log_then_recommend_flow():
    with _client() as c:
        r = c.post("/recommend", json={
            "profile": PROFILE,
            "meals_today": [{"food_id": "poha", "servings": 1, "eaten_at": "2026-12-07T08:30:00"}],
            "now": "2026-12-07T12:30:00",
        })
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["slot"] == "lunch"
    assert body["consumed"]["kcal"] == 250
    assert len(body["recommendations"]) == 3
    assert all(rec["explanation"] for rec in body["recommendations"])
    assert body["validation"]["passed"]


def test_allergy_and_jain_are_hard_constraints():
    profile = {**PROFILE, "diet": "jain", "allergies": ["dairy", "gluten"]}
    with _client() as c:
        body = c.post("/recommend", json={"profile": profile, "meals_today": [],
                                          "now": "2026-12-07T13:00:00", "top_k": 5}).json()
    from ayurvedamitra.catalogue import load_foods
    foods = load_foods()
    for rec in body["recommendations"]:
        f = foods[rec["food_id"]]
        assert not {"dairy", "gluten"} & set(f["allergens"])
        assert not {"onion_garlic", "root_veg", "meat", "fish", "egg"} & set(f["contains"])


def test_viruddha_excludes_fish_after_milk():
    with _client() as c:
        body = c.post("/recommend", json={
            "profile": {**PROFILE, "prakriti": []},
            "meals_today": [{"food_id": "turmeric_milk", "eaten_at": "2026-12-07T11:30:00"}],
            "now": "2026-12-07T12:30:00", "top_k": 5,
        }).json()
    assert "fish_curry" not in [r["food_id"] for r in body["recommendations"]]
    assert any(e["food_id"] == "fish_curry" and "VIR-01" in e["reason"] for e in body["excluded_sample"]) \
        or body["excluded_count"] >= 1


def test_no_curd_rice_at_dinner():
    with _client() as c:
        body = c.post("/recommend", json={"profile": PROFILE, "meals_today": [],
                                          "now": "2026-12-07T20:00:00", "top_k": 5}).json()
    assert body["slot"] == "dinner"
    assert "curd_rice" not in [r["food_id"] for r in body["recommendations"]]


def test_validator_rejects_medical_claims_and_made_up_numbers():
    assert check_text("This dish cures acidity.", {300})
    assert check_text("About 999 kcal.", {300})
    assert not check_text("About 300 kcal, a light pick.", {300})


def test_validator_replaces_bad_llm_text_and_bad_citations():
    rec = {"food_id": "moong_dal", "name": "Moong dal", "serving": "1 cup", "nutrition": {"kcal": 180, "protein_g": 12},
           "matched_rules": [{"id": "PRK-P-01", "text": "cooling", "weight": 1.0}],
           "explanation": "Moong dal treats inflammation.", "explanation_source": "llm", "cited_rule_ids": ["XYZ"]}
    from datetime import datetime
    state = {"profile": Profile(), "meals_today": [], "now": datetime(2026, 12, 7, 13), "recommendations": [rec],
             "slot": "lunch", "slot_kcal_target": 500, "remaining": {"kcal": 1500}, "consumed": {"kcal": 500},
             "targets": {"kcal": 2000}}
    kept, issues = validate(state)
    assert kept[0]["explanation_source"] == "template"
    assert issues


def test_custom_food_counts_in_totals_and_recommend():
    custom = {"name": "Paneer butter masala", "kcal": 420, "protein_g": 14, "carbs_g": 14, "fat_g": 33}
    with _client() as c:
        body = c.post("/recommend", json={
            "profile": PROFILE,
            "meals_today": [{"food_id": "custom_pbm", "custom": custom, "eaten_at": "2026-12-07T13:00:00", "slot": "lunch"}],
            "now": "2026-12-07T16:00:00",
        }).json()
    assert body["consumed"]["kcal"] == 420
    assert body["slot"] == "snack"


def test_parse_without_llm_returns_503():
    with _client() as c:
        r = c.post("/parse-meal", json={"text": "2 rotis and dal"})
    assert r.status_code == 503 and r.json()["detail"] == "llm_unavailable"


def test_llm_parse_output_is_validated():
    from ayurvedamitra.meal_parser import validate as v
    zero = {"name": "", "serving": "", "kcal": 0, "protein_g": 0, "carbs_g": 0, "fat_g": 0, "fiber_g": 0}
    out = v({"notes": "", "items": [
        {"text": "4 rotis", "catalogue_id": "chapati", "servings": 2, "confidence": "high", "estimate": zero, "emoji": "x"},
        {"text": "pbm", "catalogue_id": "", "servings": 1, "confidence": "medium", "emoji": "🍛",
         "estimate": {"name": "Paneer butter masala", "serving": "1 cup", "kcal": 420, "protein_g": 14, "carbs_g": 14,
                      "fat_g": 33, "fiber_g": 2}},
        {"text": "bad", "catalogue_id": "not_a_dish", "servings": 1, "confidence": "low", "emoji": "?",
         "estimate": {"name": "Mystery", "serving": "1", "kcal": 100, "protein_g": 50, "carbs_g": 50, "fat_g": 20,
                      "fiber_g": 0}},
    ]})
    a, b, c = out.items
    assert a.kind == "catalogue" and a.servings == 2 and a.emoji == "🫓"
    assert b.kind == "ai-estimate" and b.custom.nutrition_source == "ai-estimate" and not b.warnings
    assert c.kind == "ai-estimate" and any("unknown catalogue id" in w for w in c.warnings)
    assert any("does not match macros" in w for w in c.warnings)


def test_every_dish_has_a_triguna_class():
    from ayurvedamitra.catalogue import load_foods
    assert all(f["ayurveda"]["triguna"] in ("sattvic", "rajasic", "tamasic") for f in load_foods().values())


def test_tamasic_day_steers_next_meal_to_sattvic():
    meals = [{"food_id": "samosa", "servings": 2, "eaten_at": "2026-12-07T17:00:00"},
             {"food_id": "masala_chai", "servings": 1, "eaten_at": "2026-12-07T17:00:00"}]
    with _client() as c:
        body = c.post("/recommend", json={"profile": PROFILE, "meals_today": meals,
                                          "now": "2026-12-07T20:00:00", "top_k": 5}).json()
    bal = body["triguna_today"]
    assert bal["lean"] == "tamasic" and bal["tamasic"] > 0.5
    recs = body["recommendations"]
    assert recs[0]["triguna"] == "sattvic"
    assert all(r["triguna"] != "tamasic" for r in recs)
    assert any(m["id"] == "GUNA-02" for m in recs[0]["matched_rules"])


def test_sattvic_day_is_balanced_and_empty_day_has_no_lean():
    from datetime import datetime
    from ayurvedamitra.ayurveda import triguna_balance
    from ayurvedamitra.schemas import CustomFood, MealEntry
    t = datetime(2026, 12, 7, 13)
    assert triguna_balance([]).lean == "none"
    day = [MealEntry(food_id="veg_khichdi", eaten_at=t), MealEntry(food_id="buttermilk", eaten_at=t),
           MealEntry(food_id="custom_x", eaten_at=t,
                     custom=CustomFood(name="Fruit bowl", kcal=150, triguna="sattvic"))]
    b = triguna_balance(day)
    assert b.lean == "sattvic" and b.sattvic == 1.0


def test_app_token_guards_everything_but_health(monkeypatch):
    monkeypatch.setenv("AYURVEDAMITRA_APP_TOKEN", "s3cret")
    with _client() as c:
        assert c.get("/health").status_code == 200
        assert c.get("/health/").status_code in (200, 307)
        assert c.get("/capabilities").status_code == 401
        assert c.get("/capabilities", headers={"X-App-Token": "wrong"}).status_code == 401
        assert c.get("/capabilities").json()["detail"] == "sign_in_required"
        assert c.get("/capabilities", headers={"X-App-Token": "s3cret"}).status_code == 200


def test_vercel_entry_point_imports():
    import importlib.util, pathlib
    spec = importlib.util.spec_from_file_location("vercel_index", pathlib.Path(__file__).parents[2] / "app.py")
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    assert mod.app.title == "AyurvedaMitra API"


def test_supabase_session_is_checked_and_cached(monkeypatch):
    import httpx
    from ayurvedamitra import auth
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_ANON_KEY", "anon")
    monkeypatch.delenv("AYURVEDAMITRA_APP_TOKEN", raising=False)
    auth._verified.clear()
    calls = []

    async def fake_get(self, url, headers=None):
        calls.append(url)
        ok = headers["Authorization"] == "Bearer good"
        return httpx.Response(200 if ok else 401, json={})

    monkeypatch.setattr(httpx.AsyncClient, "get", fake_get)
    with _client() as c:
        assert c.get("/capabilities").status_code == 401
        assert c.get("/capabilities", headers={"Authorization": "Bearer bad"}).status_code == 401
        assert c.get("/capabilities", headers={"Authorization": "Bearer good"}).status_code == 200
        assert c.get("/capabilities", headers={"Authorization": "Bearer good"}).status_code == 200
    assert calls.count("https://example.supabase.co/auth/v1/user") == 2  # bad once, good once (then cached)
