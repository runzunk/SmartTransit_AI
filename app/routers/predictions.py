"""AI ETA & Delay Prediction Endpoints (/api/predictions/eta, /api/predictions/delay)."""
from typing import Dict, List, Optional, Tuple

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Bus, Prediction, Route, Schedule, Stop
from app.schemas import DelayPredictionOut, ETAPredictionOut
from app.services.ai_predictor import get_runtime_config, predictor

router = APIRouter(prefix="/api/predictions", tags=["AI Predictions"])


@router.get("/eta", response_model=List[ETAPredictionOut])
def predict_eta(
    bus_id: Optional[int] = Query(default=None),
    route_id: Optional[int] = Query(default=None),
    stop_id: Optional[int] = Query(default=None),
    model: Optional[str] = Query(default=None),
    persist: bool = Query(default=True),
    db: Session = Depends(get_db),
):
    """Compute segment-based ETA predictions for a bus/stop or all active buses."""
    query = db.query(Bus).filter(Bus.status.in_(["active", "delayed"]))
    if bus_id is not None:
        query = query.filter(Bus.id == bus_id)
    if route_id is not None:
        query = query.filter(Bus.current_route_id == route_id)
    buses = query.all()
    if not buses:
        return []

    route_ids = {bus.current_route_id for bus in buses if bus.current_route_id}
    routes = (
        db.query(Route).filter(Route.id.in_(route_ids)).all() if route_ids else []
    )
    routes_by_id = {route.id: route for route in routes}

    stops_by_route: Dict[int, List[Stop]] = {}
    if route_ids:
        for stop in (
            db.query(Stop)
            .filter(Stop.route_id.in_(route_ids))
            .order_by(Stop.route_id.asc(), Stop.sequence_order.asc())
            .all()
        ):
            stops_by_route.setdefault(stop.route_id, []).append(stop)

    trip_ids = {bus.active_trip_id for bus in buses if bus.active_trip_id}
    schedule_cache: Dict[Tuple[Optional[str], int], Schedule] = {}
    if trip_ids:
        schedule_cache = {
            (schedule.trip_id, schedule.stop_id): schedule
            for schedule in db.query(Schedule)
            .filter(Schedule.trip_id.in_(trip_ids))
            .all()
        }
    runtime_config = get_runtime_config(db)

    results: List[ETAPredictionOut] = []
    for bus in buses:
        if not bus.current_route_id:
            continue
        stops = stops_by_route.get(bus.current_route_id, [])
        if not stops:
            continue

        if stop_id is not None:
            target = next((s for s in stops if s.id == stop_id), None)
            if not target:
                continue
        else:
            # Default to next upcoming stop (or final terminus if near end)
            next_seq = min(bus.current_stop_seq + 1, stops[-1].sequence_order)
            target = next((s for s in stops if s.sequence_order == next_seq), stops[-1])

        pred = predictor.predict_stop_eta(
            db,
            bus,
            target,
            model_override=model,
            persist=persist,
            runtime_config=runtime_config,
            route=routes_by_id.get(bus.current_route_id),
            route_stops=stops,
            schedule_cache=schedule_cache,
            commit=False,
        )
        results.append(ETAPredictionOut(**pred))
    if persist and results:
        db.commit()
    return results


@router.get("/delay", response_model=List[DelayPredictionOut])
def predict_delay(
    route_id: Optional[int] = Query(default=None),
    bus_id: Optional[int] = Query(default=None),
    stop_id: Optional[int] = Query(default=None),
    db: Session = Depends(get_db),
):
    """Return delay predictions across active buses (Eq. 4)."""
    etas = predict_eta(bus_id=bus_id, route_id=route_id, stop_id=stop_id, persist=False, db=db)
    return [
        DelayPredictionOut(
            bus_id=e.bus_id,
            bus_number=e.bus_number,
            route_code=e.route_code,
            stop_id=e.stop_id,
            stop_name=e.stop_name,
            scheduled_arrival_iso=e.scheduled_arrival_iso,
            predicted_eta_iso=e.predicted_eta_iso,
            predicted_delay_sec=e.predicted_delay_sec,
            predicted_delay_min=round(e.predicted_delay_sec / 60.0, 1),
            delay_category=e.delay_category,
            confidence_score=e.confidence_score,
            model_used=e.model_used,
            fallback_to_schedule=e.fallback_to_schedule,
        )
        for e in etas
    ]


@router.get("/route-stops")
def predict_all_stops_for_bus(
    bus_id: int = Query(...),
    model: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
):
    """Return upcoming stop-by-stop ETA & delay predictions for a single bus."""
    bus = db.query(Bus).filter(Bus.id == bus_id).first()
    if not bus or not bus.current_route_id:
        raise HTTPException(status_code=404, detail="Active bus with route not found")

    stops = (
        db.query(Stop)
        .filter(Stop.route_id == bus.current_route_id)
        .order_by(Stop.sequence_order.asc())
        .all()
    )
    upcoming = [s for s in stops if s.sequence_order > bus.current_stop_seq] or [stops[-1]]
    return [predictor.predict_stop_eta(db, bus, st, model_override=model, persist=False) for st in upcoming]


@router.get("/history")
def recent_predictions(limit: int = Query(default=25, ge=1, le=200), db: Session = Depends(get_db)):
    """Return recent persisted prediction records from `predictions` table."""
    rows = db.query(Prediction).order_by(Prediction.created_at.desc()).limit(limit).all()
    return [
        {
            "id": p.id,
            "bus_number": p.bus.bus_number if p.bus else None,
            "route_code": p.route.route_code if p.route else None,
            "stop_name": p.stop.name if p.stop else None,
            "model_used": p.model_used,
            "predicted_remaining_sec": p.predicted_remaining_sec,
            "predicted_delay_sec": p.predicted_delay_sec,
            "delay_category": p.delay_category,
            "confidence_score": p.confidence_score,
            "fallback_to_schedule": p.fallback_to_schedule,
            "created_at": p.created_at.isoformat(),
        }
        for p in rows
    ]
