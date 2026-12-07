"""Food catalogue and rule base: JSON files in app/data are the source, mirrored into SQLite."""
from __future__ import annotations

import json
import logging
import os
import sqlite3
from functools import lru_cache
from pathlib import Path

DATA_DIR = Path(os.environ.get("AYURVEDAMITRA_DATA_DIR", Path(__file__).resolve().parents[2] / "data"))
# On Vercel only /tmp is writable (and it is wiped between cold starts), so the log there is best-effort.
_DEFAULT_DB = Path("/tmp/ayurvedamitra.db") if os.environ.get("VERCEL") else Path(__file__).resolve().parents[1] / "ayurvedamitra.db"
DB_PATH = Path(os.environ.get("AYURVEDAMITRA_DB", _DEFAULT_DB))


@lru_cache
def load_foods() -> dict[str, dict]:
    raw = json.loads((DATA_DIR / "foods.json").read_text(encoding="utf-8"))
    foods = {}
    for f in raw["foods"]:
        f.setdefault("nutrition_source", "approx-unverified")
        foods[f["id"]] = f
    return foods


@lru_cache
def load_rules() -> list[dict]:
    raw = json.loads((DATA_DIR / "rules.json").read_text(encoding="utf-8"))
    return raw["rules"]


def catalogue_meta() -> dict:
    raw = json.loads((DATA_DIR / "foods.json").read_text(encoding="utf-8"))
    return {"catalogue_version": raw["catalogue_version"], "nutrition_source_note": raw["nutrition_source_note"]}


def init_db() -> None:
    """Mirror the JSON into SQLite and create the recommendation log table."""
    con = sqlite3.connect(DB_PATH)
    with con:
        con.executescript(
            """
            CREATE TABLE IF NOT EXISTS foods (id TEXT PRIMARY KEY, name TEXT, json TEXT);
            CREATE TABLE IF NOT EXISTS rules (id TEXT PRIMARY KEY, type TEXT, json TEXT);
            CREATE TABLE IF NOT EXISTS recommendation_log (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                created_at TEXT DEFAULT CURRENT_TIMESTAMP,
                request_json TEXT, response_json TEXT);
            """
        )
        con.execute("DELETE FROM foods")
        con.execute("DELETE FROM rules")
        con.executemany(
            "INSERT INTO foods VALUES (?,?,?)",
            [(f["id"], f["name"], json.dumps(f)) for f in load_foods().values()],
        )
        con.executemany(
            "INSERT INTO rules VALUES (?,?,?)", [(r["id"], r["type"], json.dumps(r)) for r in load_rules()]
        )
    con.close()


def log_recommendation(request_json: str, response_json: str) -> None:
    """Best-effort audit log; never fails the request (serverless hosts may skip startup or wipe /tmp)."""
    try:
        if not DB_PATH.exists():
            init_db()
        con = sqlite3.connect(DB_PATH)
        with con:
            con.execute(
                "INSERT INTO recommendation_log (request_json, response_json) VALUES (?,?)",
                (request_json, response_json),
            )
        con.close()
    except sqlite3.Error as exc:
        logging.getLogger(__name__).warning("recommendation log skipped: %s", exc)
