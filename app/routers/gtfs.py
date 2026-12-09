"""GTFS Static, GTFS-Realtime, Data Validation, and Live Simulator Endpoints."""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User
from app.schemas import SimulatorControl
from app.security import require_roles
from app.services.gtfs_service import build_gtfs_realtime, build_gtfs_static, validate_gtfs_realtime
from app.services.simulator import apply_simulator_control

router = APIRouter(prefix="/api", tags=["GTFS & Simulator"])


@router.get("/gtfs/static")
def get_gtfs_static(db: Session = Depends(get_db)):
    """Return GTFS Static entities (routes, stops, trips, stop_times)."""
    return build_gtfs_static(db)


@router.get("/gtfs/realtime")
def get_gtfs_realtime(db: Session = Depends(get_db)):
    """Return GTFS-Realtime VehiclePositions, TripUpdates, ServiceAlerts, and validation report."""
    return build_gtfs_realtime(db)


@router.get("/gtfs/validate")
def get_gtfs_validation(db: Session = Depends(get_db)):
    """Run Section 6.5 GTFS-Realtime validation checks."""
    return validate_gtfs_realtime(db)


@router.post("/simulator/control")
def control_simulator(
    payload: SimulatorControl,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    """Control live fleet simulation or inject/clear GPS & traffic conditions."""
    return apply_simulator_control(
        db=db,
        action=payload.action,
        bus_id=payload.bus_id,
        traffic_condition=payload.traffic_condition,
        weather=payload.weather,
        actor=current_user.username,
    )
