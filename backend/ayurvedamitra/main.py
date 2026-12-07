"""FastAPI app for AyurvedaMitra."""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException

load_dotenv()

from . import catalogue, nutrition  # noqa: E402
from .graph import GRAPH  # noqa: E402
from .schemas import (  # noqa: E402
    Excluded, Nutrients, Recommendation, RecommendRequest, RecommendResponse, TotalsRequest, ValidationReport,
)

logging.basicConfig(level=logging.INFO)

DISCLAIMER = (
    "General wellness suggestions only, not medical advice. Prakriti is self-reported. "
    "Ayurvedic rules are a draft pending practitioner review; nutrition values are approximate until "
    "replaced with ICMR-NIN IFCT 2017 data."
)


@asynccontextmanager
async def lifespan(_: FastAPI):
    catalogue.init_db()
    yield


app = FastAPI(title="AyurvedaMitra API", version="0.1.0", lifespan=lifespan)


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/foods")
def foods():
    return {**catalogue.catalogue_meta(), "foods": list(catalogue.load_foods().values())}


@app.get("/rules")
def rules():
    return {"rules": catalogue.load_rules()}


@app.post("/nutrition/totals", response_model=Nutrients)
def totals(req: TotalsRequest):
    try:
        return nutrition.totals(req.meals)
    except KeyError as e:
        raise HTTPException(400, str(e)) from e


@app.post("/recommend", response_model=RecommendResponse)
def recommend(req: RecommendRequest):
    unknown = [m.food_id for m in req.meals_today if m.food_id not in catalogue.load_foods()]
    if unknown:
        raise HTTPException(400, f"Unknown food ids: {unknown}")
    state = GRAPH.invoke({
        "profile": req.profile, "meals_today": req.meals_today, "now": req.now,
        "top_k": req.top_k, "use_llm": req.use_llm, "trace": [],
    })
    resp = RecommendResponse(
        slot=state["slot"], season=state["season"],
        consumed=state["consumed"], targets=state["targets"], remaining=state["remaining"],
        slot_kcal_target=state["slot_kcal_target"],
        recommendations=[Recommendation(**r) for r in state["recommendations"]],
        excluded_count=len(state["excluded"]),
        excluded_sample=[Excluded(**e) for e in state["excluded"][:10]],
        validation=ValidationReport(passed=not state["validation_issues"], issues=state["validation_issues"]),
        trace=state["trace"],
        disclaimer=DISCLAIMER,
    )
    catalogue.log_recommendation(req.model_dump_json(), resp.model_dump_json())
    return resp
