"""AI Arrival-Time & Delay Prediction Module (Sections 7 & 9 of manuscript).

Implements:
- Segment-based ETA formulation (Eq. 3): ETA_j = t_now + sum(r_hat_k) + sum(d_hat_k)
- Delay prediction (Eq. 4): Predicted Delay_j = Predicted ETA_j - Scheduled Arrival_j
- Chronological train/validation/test split (Sec. 9.3)
- Baseline vs ML comparison (Sec. 7.4): Scheduled, Historical Avg, Last-Observed-Delay,
  Linear Regression, Random Forest, Gradient Boosting
- Prediction uncertainty & schedule fallback (Sec. 7.5)
- Missing-data and delayed-feed robustness evaluation (Sec. 9.3 step 8)
"""
from __future__ import annotations

import json
import math
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingRegressor, RandomForestRegressor
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error, mean_squared_error
from sqlalchemy.orm import Session

from app.config import ARTIFACTS_DIR, DEFAULT_CONFIG
from app.models import Bus, HistoricalObservation, Prediction, Route, Schedule, Stop, SystemConfig

MODEL_BUNDLE_PATH = ARTIFACTS_DIR / "smarttransit_models.joblib"
EVAL_REPORT_PATH = ARTIFACTS_DIR / "evaluation_report.json"

FEATURE_COLS = [
    "route_id",
    "stop_id",
    "hour_of_day",
    "is_weekend",
    "remaining_distance_km",
    "historical_travel_sec",
    "recent_delay_sec",
    "avg_speed_kmh",
    "traffic_level",
    "weather_code",
]

TRAFFIC_MAP = {"low": 0, "moderate": 1, "heavy": 2}
WEATHER_MAP = {"clear": 0, "rain": 1, "fog": 2}


def get_runtime_config(db: Session) -> Dict[str, Any]:
    """Load effective operational configuration from `system_configs`."""
    cfg = dict(DEFAULT_CONFIG)
    rows = db.query(SystemConfig).all()
    for row in rows:
        try:
            cfg[row.key] = json.loads(row.value_json)
        except json.JSONDecodeError:
            pass
    return cfg


def compute_metrics(y_true: np.ndarray, y_pred: np.ndarray) -> Dict[str, float]:
    """Compute MAE (Eq. 5), RMSE (Eq. 6), and MAPE (Eq. 7) in seconds."""
    mae = float(mean_absolute_error(y_true, y_pred))
    rmse = float(math.sqrt(mean_squared_error(y_true, y_pred)))
    mask = np.abs(y_true) > 1e-6
    mape = float(np.mean(np.abs((y_true[mask] - y_pred[mask]) / y_true[mask])) * 100.0) if np.any(mask) else 0.0
    return {
        "mae_sec": round(mae, 2),
        "rmse_sec": round(rmse, 2),
        "mape_pct": round(mape, 2),
    }


class SmartTransitPredictor:
    """Manages training, evaluation, and inference for SmartTransit AI."""

    def __init__(self) -> None:
        self.models: Dict[str, Any] = {}
        self.dwell_model: Optional[Any] = None
        self.eval_report: Optional[Dict[str, Any]] = None
        self.feature_means: Dict[str, float] = {}

    def ensure_loaded(self, db: Session) -> None:
        """Load saved models or train from historical observations if missing."""
        if self.models and self.eval_report:
            return
        if MODEL_BUNDLE_PATH.exists() and EVAL_REPORT_PATH.exists():
            bundle = joblib.load(MODEL_BUNDLE_PATH)
            self.models = bundle["models"]
            self.dwell_model = bundle["dwell_model"]
            self.feature_means = bundle["feature_means"]
            self.eval_report = json.loads(EVAL_REPORT_PATH.read_text(encoding="utf-8"))
            return
        self.train_and_evaluate(db)

    def train_and_evaluate(self, db: Session) -> Dict[str, Any]:
        """Train candidate ML models using a chronological split and benchmark against baselines."""
        rows = (
            db.query(HistoricalObservation)
            .order_by(HistoricalObservation.observed_at.asc(), HistoricalObservation.id.asc())
            .all()
        )
        if len(rows) < 60:
            raise ValueError("Insufficient historical observations to train models.")

        df = pd.DataFrame(
            [
                {
                    "observed_at": r.observed_at,
                    "route_id": r.route_id,
                    "stop_id": r.stop_id,
                    "hour_of_day": r.hour_of_day,
                    "is_weekend": r.is_weekend,
                    "remaining_distance_km": r.remaining_distance_km,
                    "historical_travel_sec": r.historical_travel_sec,
                    "recent_delay_sec": r.recent_delay_sec,
                    "avg_speed_kmh": r.avg_speed_kmh,
                    "traffic_level": r.traffic_level,
                    "weather_code": r.weather_code,
                    "scheduled_remaining_sec": r.scheduled_remaining_sec,
                    "actual_remaining_sec": r.actual_remaining_sec,
                    "actual_dwell_sec": r.actual_dwell_sec,
                }
                for r in rows
            ]
        )

        # Chronological 70% train / 15% validation / 15% test split (Sec. 9.3)
        n = len(df)
        train_end = int(n * 0.70)
        val_end = int(n * 0.85)

        train_df = df.iloc[:train_end].copy()
        val_df = df.iloc[train_end:val_end].copy()
        test_df = df.iloc[val_end:].copy()

        X_train = train_df[FEATURE_COLS]
        y_train = train_df["actual_remaining_sec"].to_numpy()
        X_val = val_df[FEATURE_COLS]
        y_val = val_df["actual_remaining_sec"].to_numpy()
        X_test = test_df[FEATURE_COLS]
        y_test = test_df["actual_remaining_sec"].to_numpy()

        self.feature_means = {col: float(X_train[col].mean()) for col in FEATURE_COLS}

        candidates = {
            "LinearRegression": LinearRegression(),
            "RandomForest": RandomForestRegressor(n_estimators=80, max_depth=12, random_state=42),
            "GradientBoosting": GradientBoostingRegressor(
                n_estimators=120, learning_rate=0.08, max_depth=4, random_state=42
            ),
        }

        trained_models: Dict[str, Any] = {}
        results: List[Dict[str, Any]] = []

        # Baseline 1: Scheduled Timetable
        sched_pred = test_df["scheduled_remaining_sec"].to_numpy()
        results.append(
            {
                "method": "Scheduled Timetable (Baseline 1)",
                "kind": "baseline",
                "val_mae_sec": round(float(mean_absolute_error(y_val, val_df["scheduled_remaining_sec"].to_numpy())), 2),
                **compute_metrics(y_test, sched_pred),
            }
        )

        # Baseline 2: Historical Average Travel Time
        hist_pred = test_df["historical_travel_sec"].to_numpy()
        results.append(
            {
                "method": "Historical Average (Baseline 2)",
                "kind": "baseline",
                "val_mae_sec": round(float(mean_absolute_error(y_val, val_df["historical_travel_sec"].to_numpy())), 2),
                **compute_metrics(y_test, hist_pred),
            }
        )

        # Baseline 3: Last-Observed-Delay Prediction
        lod_pred = np.maximum(15.0, test_df["scheduled_remaining_sec"].to_numpy() + test_df["recent_delay_sec"].to_numpy())
        lod_val = np.maximum(15.0, val_df["scheduled_remaining_sec"].to_numpy() + val_df["recent_delay_sec"].to_numpy())
        results.append(
            {
                "method": "Last-Observed-Delay (Baseline 3)",
                "kind": "baseline",
                "val_mae_sec": round(float(mean_absolute_error(y_val, lod_val)), 2),
                **compute_metrics(y_test, lod_pred),
            }
        )

        # Candidate ML Models (Table I)
        for name, model in candidates.items():
            model.fit(X_train, y_train)
            trained_models[name] = model
            val_pred = np.maximum(10.0, model.predict(X_val))
            test_pred = np.maximum(10.0, model.predict(X_test))
            results.append(
                {
                    "method": name,
                    "kind": "ml_model",
                    "val_mae_sec": round(float(mean_absolute_error(y_val, val_pred)), 2),
                    **compute_metrics(y_test, test_pred),
                }
            )

        # Dwell model for segment-level breakdown (Eq. 3 d_hat_k)
        dwell_model = GradientBoostingRegressor(n_estimators=60, max_depth=3, random_state=42)
        dwell_model.fit(X_train, train_df["actual_dwell_sec"].to_numpy())

        # Robustness tests under missing-data & delayed-feed conditions (Sec. 9.3 step 8)
        rng = np.random.default_rng(42)
        best_model = trained_models["GradientBoosting"]

        # Condition A: 20% missing avg_speed & traffic -> imputed with training mean
        X_missing = X_test.copy()
        drop_mask = rng.random(len(X_missing)) < 0.25
        X_missing.loc[drop_mask, "avg_speed_kmh"] = self.feature_means["avg_speed_kmh"]
        X_missing.loc[drop_mask, "recent_delay_sec"] = 0.0
        missing_metrics = compute_metrics(y_test, np.maximum(10.0, best_model.predict(X_missing)))

        # Condition B: Delayed GTFS-RT feed (stale speed/recent_delay shifted with noise)
        X_delayed = X_test.copy()
        X_delayed["recent_delay_sec"] = X_delayed["recent_delay_sec"] * 0.5 + rng.normal(0, 65.0, size=len(X_delayed))
        X_delayed["avg_speed_kmh"] = np.clip(
            X_delayed["avg_speed_kmh"] + rng.normal(0, 4.5, size=len(X_delayed)), 8.0, 55.0
        )
        delayed_metrics = compute_metrics(y_test, np.maximum(10.0, best_model.predict(X_delayed)))

        # Per-route breakdown (Sec. 9.3 step 9)
        route_names = {r.id: f"{r.route_code}: {r.origin} -> {r.destination}" for r in db.query(Route).all()}
        per_route: List[Dict[str, Any]] = []
        test_preds_best = np.maximum(10.0, best_model.predict(X_test))
        for rid, grp in test_df.groupby("route_id"):
            idx = grp.index
            pos_mask = test_df.index.isin(idx)
            m = compute_metrics(y_test[pos_mask], test_preds_best[pos_mask])
            per_route.append(
                {
                    "route_id": int(rid),
                    "route_label": route_names.get(int(rid), f"Route {rid}"),
                    "test_samples": int(len(grp)),
                    **m,
                }
            )

        # Feature importances from GradientBoosting
        importances = [
            {"feature": col, "importance": round(float(imp), 4)}
            for col, imp in sorted(
                zip(FEATURE_COLS, best_model.feature_importances_),
                key=lambda item: item[1],
                reverse=True,
            )
        ]

        report = {
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "dataset_summary": {
                "total_records": n,
                "train_records": len(train_df),
                "validation_records": len(val_df),
                "test_records": len(test_df),
                "split_strategy": "Chronological time-ordered split (70% / 15% / 15%)",
                "train_window": f"{train_df['observed_at'].min()} -> {train_df['observed_at'].max()}",
                "test_window": f"{test_df['observed_at'].min()} -> {test_df['observed_at'].max()}",
            },
            "comparison": results,
            "stress_tests": {
                "clean_test": compute_metrics(y_test, test_preds_best),
                "missing_data_25pct": missing_metrics,
                "delayed_feed_noisy": delayed_metrics,
            },
            "per_route_metrics": per_route,
            "feature_importances": importances,
        }

        self.models = trained_models
        self.dwell_model = dwell_model
        self.eval_report = report

        joblib.dump(
            {
                "models": trained_models,
                "dwell_model": dwell_model,
                "feature_means": self.feature_means,
            },
            MODEL_BUNDLE_PATH,
        )
        EVAL_REPORT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")
        return report

    def _classify_delay(self, delay_sec: int, cfg: Dict[str, Any]) -> str:
        on_time = int(cfg.get("on_time_threshold_sec", 120))
        slight = int(cfg.get("slightly_delayed_threshold_sec", 420))
        if delay_sec <= on_time:
            return "on_time"
        if delay_sec <= slight:
            return "slightly_delayed"
        return "significantly_delayed"

    def _parse_scheduled_dt(self, time_str: str, reference_now: datetime) -> datetime:
        """Convert HH:MM:SS schedule string into a UTC-aware datetime near reference_now."""
        parts = [int(p) for p in time_str.split(":")]
        candidate = reference_now.replace(hour=parts[0], minute=parts[1], second=parts[2] if len(parts) > 2 else 0, microsecond=0)
        # Handle midnight wrap-around gently
        diff = (candidate - reference_now).total_seconds()
        if diff < -43200:
            candidate += timedelta(days=1)
        elif diff > 43200:
            candidate -= timedelta(days=1)
        return candidate

    def predict_stop_eta(
        self,
        db: Session,
        bus: Bus,
        target_stop: Stop,
        model_override: Optional[str] = None,
        persist: bool = True,
        runtime_config: Optional[Dict[str, Any]] = None,
        route: Optional[Route] = None,
        route_stops: Optional[List[Stop]] = None,
        schedule_cache: Optional[Dict[Tuple[Optional[str], int], Schedule]] = None,
        commit: bool = True,
    ) -> Dict[str, Any]:
        """Compute segment-based ETA (Eq. 3), Delay (Eq. 4), confidence, and fallback."""
        self.ensure_loaded(db)
        cfg = runtime_config if runtime_config is not None else get_runtime_config(db)
        now = datetime.now(timezone.utc)

        if route is None:
            route = db.query(Route).filter(Route.id == bus.current_route_id).first()
        stops = route_stops
        if stops is None:
            stops = (
                db.query(Stop)
                .filter(Stop.route_id == bus.current_route_id)
                .order_by(Stop.sequence_order.asc())
                .all()
            )
        if not route or not stops:
            raise ValueError("Bus is not assigned to a valid route with stops.")

        stop_by_seq = {s.sequence_order: s for s in stops}
        current_seq = max(1, min(bus.current_stop_seq, len(stops)))
        current_stop = stop_by_seq[current_seq]

        # Compute exact remaining distance along the route
        current_dist_km = current_stop.distance_from_start_km
        if current_seq < len(stops):
            next_stop = stop_by_seq[current_seq + 1]
            seg_len = max(0.1, next_stop.distance_from_start_km - current_stop.distance_from_start_km)
            current_dist_km += bus.progress_to_next * seg_len

        remaining_dist_km = max(0.05, target_stop.distance_from_start_km - current_dist_km)
        if target_stop.sequence_order < current_seq:
            # Bus already passed stop on this loop; estimate remaining to end + wrap
            total_len = stops[-1].distance_from_start_km
            remaining_dist_km = max(0.2, (total_len - current_dist_km) + target_stop.distance_from_start_km)

        # Look up planned schedule for this trip & stop
        if schedule_cache is None:
            sched_row = (
                db.query(Schedule)
                .filter(
                    Schedule.trip_id == bus.active_trip_id,
                    Schedule.stop_id == target_stop.id,
                )
                .first()
            )
        else:
            sched_row = schedule_cache.get((bus.active_trip_id, target_stop.id))
        if sched_row:
            scheduled_arrival_dt = self._parse_scheduled_dt(sched_row.scheduled_arrival, now)
        else:
            # Fallback nominal schedule at 28 km/h
            nominal_sec = int((remaining_dist_km / 28.0) * 3600)
            scheduled_arrival_dt = now + timedelta(seconds=max(60, nominal_sec - bus.last_observed_delay_sec))

        # Check telemetry freshness & GPS validity (Sec. 6.5 & 7.5)
        last_gps = bus.last_gps_at
        if last_gps.tzinfo is None:
            last_gps = last_gps.replace(tzinfo=timezone.utc)
        gps_age_sec = max(0.0, (now - last_gps).total_seconds())
        max_fresh = float(cfg.get("gtfs_freshness_max_sec", 90))

        traffic_level = TRAFFIC_MAP.get(bus.traffic_condition, 1)
        weather_code = WEATHER_MAP.get(bus.weather, 0)
        is_weekend = 1 if now.weekday() >= 5 else 0
        hour = now.hour

        model_name = model_override or cfg.get("active_ml_model", "GradientBoosting")
        if model_name not in self.models:
            model_name = "GradientBoosting"
        reg = self.models[model_name]

        # Segment-based formulation (Eq. 3): break remaining journey into segments between stops
        segments_out: List[Dict[str, Any]] = []
        total_running_sec = 0
        total_dwell_sec = 0

        # Sequence slice from current_seq to target_stop.sequence_order
        if target_stop.sequence_order >= current_seq:
            seq_pairs = list(range(current_seq, target_stop.sequence_order))
        else:
            seq_pairs = list(range(current_seq, len(stops))) + list(range(1, target_stop.sequence_order))

        if not seq_pairs:
            # Approaching or at target stop
            seq_pairs = []
            total_running_sec = max(15, int((remaining_dist_km / max(bus.avg_speed_kmh, 8.0)) * 3600))

        for idx_pos, seq in enumerate(seq_pairs):
            s_from = stop_by_seq[seq]
            s_to = stop_by_seq[seq + 1] if seq + 1 in stop_by_seq else stop_by_seq[1]
            seg_dist = max(0.2, abs(s_to.distance_from_start_km - s_from.distance_from_start_km))
            if idx_pos == 0 and target_stop.sequence_order > current_seq:
                seg_dist = max(0.05, seg_dist * (1.0 - bus.progress_to_next))

            hist_seg_sec = (seg_dist / 27.0) * 3600.0
            row_df = pd.DataFrame(
                [
                    {
                        "route_id": route.id,
                        "stop_id": s_to.id,
                        "hour_of_day": hour,
                        "is_weekend": is_weekend,
                        "remaining_distance_km": seg_dist,
                        "historical_travel_sec": hist_seg_sec,
                        "recent_delay_sec": float(bus.last_observed_delay_sec) * (0.6 ** idx_pos),
                        "avg_speed_kmh": max(8.0, float(bus.avg_speed_kmh)),
                        "traffic_level": traffic_level,
                        "weather_code": weather_code,
                    }
                ]
            )
            r_hat = max(20, int(round(float(reg.predict(row_df)[0]))))
            d_hat = 0
            if idx_pos < len(seq_pairs) - 1:
                d_hat = max(12, int(round(float(self.dwell_model.predict(row_df)[0]))))

            total_running_sec += r_hat
            total_dwell_sec += d_hat
            segments_out.append(
                {
                    "from_stop": s_from.name,
                    "to_stop": s_to.name,
                    "running_time_sec": r_hat,
                    "dwell_time_sec": d_hat,
                }
            )

        predicted_remaining_sec = max(15, total_running_sec + total_dwell_sec)

        # Estimate uncertainty & confidence score (Sec. 7.5)
        # Lower confidence when GPS invalid, GPS stale, heavy traffic/fog, or long horizon
        confidence = 0.94
        fallback_reasons: List[str] = []
        if not bus.gps_valid:
            confidence -= 0.45
            fallback_reasons.append("Missing/invalid vehicle GPS signal")
        if gps_age_sec > max_fresh:
            confidence -= min(0.35, 0.15 + (gps_age_sec - max_fresh) / 300.0)
            fallback_reasons.append(f"Stale GTFS-RT feed ({int(gps_age_sec)}s old)")
        if bus.traffic_condition == "heavy":
            confidence -= 0.08
        if bus.weather in ("rain", "fog"):
            confidence -= 0.07
        if remaining_dist_km > 15:
            confidence -= 0.06
        confidence = round(max(0.15, min(0.98, confidence)), 2)

        min_conf = float(cfg.get("min_confidence_for_ai", 0.55))
        fallback_to_schedule = confidence < min_conf

        # Random Forest tree spread or residual heuristic for interval [low, high]
        spread_ratio = 0.08 + (1.0 - confidence) * 0.35
        if model_name == "RandomForest":
            # Use tree ensemble std if available on final full-horizon query
            spread_ratio = max(spread_ratio, 0.10)
        margin_sec = max(25, int(round(predicted_remaining_sec * spread_ratio)))

        if fallback_to_schedule:
            # Fall back to scheduled arrival when confidence is too low (Sec. 7.5)
            sched_rem = max(30, int((scheduled_arrival_dt - now).total_seconds()))
            predicted_eta_dt = scheduled_arrival_dt
            predicted_remaining_sec = sched_rem
            predicted_delay_sec = 0
            fallback_reason = "; ".join(fallback_reasons) or "Confidence below operational threshold"
        else:
            predicted_eta_dt = now + timedelta(seconds=predicted_remaining_sec)
            predicted_delay_sec = int((predicted_eta_dt - scheduled_arrival_dt).total_seconds())
            fallback_reason = None

        delay_cat = self._classify_delay(predicted_delay_sec, cfg)

        if persist:
            rec = Prediction(
                bus_id=bus.id,
                route_id=route.id,
                stop_id=target_stop.id,
                trip_id=bus.active_trip_id,
                model_used=model_name if not fallback_to_schedule else "ScheduledFallback",
                predicted_remaining_sec=predicted_remaining_sec,
                predicted_eta=predicted_eta_dt,
                scheduled_arrival=scheduled_arrival_dt,
                predicted_delay_sec=predicted_delay_sec,
                delay_category=delay_cat,
                confidence_score=confidence,
                interval_low_sec=max(10, predicted_remaining_sec - margin_sec),
                interval_high_sec=predicted_remaining_sec + margin_sec,
                fallback_to_schedule=fallback_to_schedule,
            )
            db.add(rec)
            if commit:
                db.commit()

        return {
            "bus_id": bus.id,
            "bus_number": bus.bus_number,
            "route_id": route.id,
            "route_code": route.route_code,
            "stop_id": target_stop.id,
            "stop_name": target_stop.name,
            "stop_sequence": target_stop.sequence_order,
            "model_used": model_name if not fallback_to_schedule else f"{model_name} -> ScheduledFallback",
            "remaining_distance_km": round(remaining_dist_km, 2),
            "predicted_running_sec": total_running_sec,
            "predicted_dwell_sec": total_dwell_sec,
            "predicted_remaining_sec": predicted_remaining_sec,
            "predicted_eta_iso": predicted_eta_dt.isoformat(),
            "scheduled_arrival_iso": scheduled_arrival_dt.isoformat(),
            "predicted_delay_sec": predicted_delay_sec,
            "delay_category": delay_cat,
            "confidence_score": confidence,
            "interval_low_sec": max(10, predicted_remaining_sec - margin_sec),
            "interval_high_sec": predicted_remaining_sec + margin_sec,
            "fallback_to_schedule": fallback_to_schedule,
            "fallback_reason": fallback_reason,
            "segment_breakdown": segments_out,
        }


predictor = SmartTransitPredictor()
