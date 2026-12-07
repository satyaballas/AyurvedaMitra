"""Vercel entry point (FastAPI zero-config looks for `app` in a root-level app.py).

The real app lives in backend/ayurvedamitra; the dish and rule data in data/ is read from there.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "backend"))

from ayurvedamitra.main import app  # noqa: E402,F401
