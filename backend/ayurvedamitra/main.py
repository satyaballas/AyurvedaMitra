"""FastAPI app for AyurvedaMitra."""
from __future__ import annotations

import hmac
import logging
import os
from contextlib import asynccontextmanager

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse

load_dotenv()

from . import catalogue, meal_parser, nutrition  # noqa: E402
from .graph import GRAPH  # noqa: E402
from .schemas import (  # noqa: E402
    Capabilities, Excluded, Nutrients, ParsePhotoRequest, ParseResponse, ParseTextRequest, Recommendation,
    RecommendRequest, RecommendResponse, TotalsRequest, ValidationReport,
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

OPEN_PATHS = {"/health"}


@app.middleware("http")
async def require_app_token(request: Request, call_next):
    """When AYURVEDAMITRA_APP_TOKEN is set (always, on a public host), every call except /health needs it.

    This stops strangers who find the URL from spending the Claude key behind /parse-meal and /recognize-photo.
    """
    expected = os.environ.get("AYURVEDAMITRA_APP_TOKEN", "")
    # Hosts may add a prefix or trailing slash to the path, so match on the last segment.
    path = "/" + request.url.path.rstrip("/").rsplit("/", 1)[-1]
    if expected and path not in OPEN_PATHS:
        given = request.headers.get("x-app-token", "")
        if not hmac.compare_digest(given.encode(), expected.encode()):
            return JSONResponse({"detail": "bad_app_token", "path": request.url.path}, status_code=401)
    return await call_next(request)


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/capabilities", response_model=Capabilities)
def capabilities():
    from .explainer import MODEL
    return Capabilities(llm=meal_parser.llm_available(), model=MODEL)


def _parse(fn, *args) -> ParseResponse:
    try:
        return fn(*args)
    except meal_parser.LLMUnavailable as e:
        raise HTTPException(503, "llm_unavailable") from e
    except Exception as e:  # network, refusal, malformed output
        logging.getLogger(__name__).warning("meal parsing failed: %s", e)
        raise HTTPException(502, f"llm_failed: {type(e).__name__}") from e


@app.post("/parse-meal", response_model=ParseResponse)
def parse_meal(req: ParseTextRequest):
    """Typed meal -> items. 503 'llm_unavailable' tells the app to use its offline fuzzy matcher."""
    return _parse(meal_parser.parse_text, req.text)


@app.post("/recognize-photo", response_model=ParseResponse)
def recognize_photo(req: ParsePhotoRequest):
    return _parse(meal_parser.parse_photo, req.image_base64, req.media_type, req.note)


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
    unknown = [m.food_id for m in req.meals_today if m.food_id not in catalogue.load_foods() and m.custom is None]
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
        triguna_today=state["triguna_today"],
        recommendations=[Recommendation(**r) for r in state["recommendations"]],
        excluded_count=len(state["excluded"]),
        excluded_sample=[Excluded(**e) for e in state["excluded"][:10]],
        validation=ValidationReport(passed=not state["validation_issues"], issues=state["validation_issues"]),
        trace=state["trace"],
        disclaimer=DISCLAIMER,
    )
    catalogue.log_recommendation(req.model_dump_json(), resp.model_dump_json())
    return resp
