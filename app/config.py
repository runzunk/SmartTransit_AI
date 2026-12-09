"""Application configuration for SmartTransit AI."""
import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
ARTIFACTS_DIR = BASE_DIR / "ml_artifacts"
ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)

DATABASE_URL = os.getenv("DATABASE_URL", f"sqlite:///{(BASE_DIR / 'smarttransit.db').as_posix()}")
SECRET_KEY = os.getenv("SMARTTRANSIT_SECRET_KEY", "smarttransit-ai-demo-secret-key-2026-change-in-prod")
TOKEN_EXPIRE_MINUTES = int(os.getenv("SMARTTRANSIT_TOKEN_EXPIRE_MINUTES", "480"))

# Default operational thresholds (configurable via Admin Dashboard)
DEFAULT_CONFIG = {
    "on_time_threshold_sec": 120,          # <= 2 min -> on_time
    "slightly_delayed_threshold_sec": 420, # 2-7 min -> slightly_delayed; > 7 min -> significantly_delayed
    "min_confidence_for_ai": 0.55,         # Below this, fall back to scheduled timetable (Sec. 7.5)
    "gtfs_freshness_max_sec": 90,          # Vehicle position older than 90s flagged stale (Sec. 6.5)
    "active_ml_model": "GradientBoosting", # GradientBoosting | RandomForest | LinearRegression
    "simulation_enabled": True,
    "simulation_speed_multiplier": 1.0,
}
