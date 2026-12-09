"""Admin Dashboard, Operator Reports, RBAC, Config, and AI Evaluation Endpoints."""
import csv
import io
import json
from typing import Any, Dict, List

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import (
    ActivityLog,
    Bus,
    Notification,
    Prediction,
    Role,
    Route,
    Schedule,
    Stop,
    SystemConfig,
    User,
)
from app.schemas import ConfigUpdate, RoleUpdatePermissions, UserCreateAdmin, UserOut, UserUpdateAdmin
from app.security import hash_password, require_roles
from app.services.ai_predictor import get_runtime_config, predictor
from app.services.gtfs_service import validate_gtfs_realtime

router = APIRouter(prefix="/api", tags=["Admin & Evaluation"])


@router.get("/admin/dashboard")
def admin_dashboard(
    db: Session = Depends(get_db),
    _admin: User = Depends(require_roles("admin")),
):
    """Centralized administrative dashboard overview (Table IV: /api/admin/dashboard)."""
    predictor.ensure_loaded(db)
    cfg = get_runtime_config(db)
    gtfs_val = validate_gtfs_realtime(db)

    total_users = db.query(User).count()
    total_buses = db.query(Bus).count()
    active_buses = db.query(Bus).filter(Bus.status.in_(["active", "delayed"])).count()
    delayed_buses = db.query(Bus).filter(Bus.last_observed_delay_sec > int(cfg["on_time_threshold_sec"])).count()
    total_routes = db.query(Route).count()
    total_stops = db.query(Stop).count()
    total_schedules = db.query(Schedule).count()
    total_predictions = db.query(Prediction).count()
    fallback_predictions = db.query(Prediction).filter(Prediction.fallback_to_schedule == True).count()  # noqa: E712

    recent_logs = db.query(ActivityLog).order_by(ActivityLog.created_at.desc()).limit(15).all()

    return {
        "kpis": {
            "total_users": total_users,
            "total_buses": total_buses,
            "active_buses": active_buses,
            "delayed_buses": delayed_buses,
            "total_routes": total_routes,
            "total_stops": total_stops,
            "total_schedules": total_schedules,
            "total_predictions": total_predictions,
            "fallback_predictions": fallback_predictions,
        },
        "gtfs_validation": gtfs_val,
        "config": cfg,
        "evaluation_summary": predictor.eval_report,
        "recent_activity": [
            {
                "id": log.id,
                "actor_username": log.actor_username,
                "actor_role": log.actor_role,
                "action": log.action,
                "resource": log.resource,
                "details": log.details,
                "created_at": log.created_at.isoformat(),
            }
            for log in recent_logs
        ],
    }


# --- User & Role Management (Sec. 4.3 & 8.3) ---
@router.get("/admin/users", response_model=List[UserOut])
def list_users(db: Session = Depends(get_db), _admin: User = Depends(require_roles("admin"))):
    users = db.query(User).order_by(User.id.asc()).all()
    return [
        UserOut(
            id=u.id,
            username=u.username,
            email=u.email,
            full_name=u.full_name,
            role=u.role.name if u.role else "passenger",
            is_active=u.is_active,
            created_at=u.created_at,
        )
        for u in users
    ]


@router.post("/admin/users", response_model=UserOut, status_code=status.HTTP_201_CREATED)
def create_user(
    payload: UserCreateAdmin,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin")),
):
    if db.query(User).filter((User.username == payload.username) | (User.email == payload.email)).first():
        raise HTTPException(status_code=400, detail="Username or email already exists")
    role = db.query(Role).filter(Role.name == payload.role_name).first()
    if not role:
        raise HTTPException(status_code=400, detail="Unknown role")
    user = User(
        username=payload.username,
        email=payload.email,
        full_name=payload.full_name,
        password_hash=hash_password(payload.password),
        role_id=role.id,
    )
    db.add(user)
    db.add(
        ActivityLog(
            actor_username=admin.username,
            actor_role="admin",
            action="user:create",
            resource=payload.username,
            details=f"role={payload.role_name}",
        )
    )
    db.commit()
    db.refresh(user)
    return UserOut(
        id=user.id,
        username=user.username,
        email=user.email,
        full_name=user.full_name,
        role=role.name,
        is_active=user.is_active,
        created_at=user.created_at,
    )


@router.put("/admin/users/{user_id}", response_model=UserOut)
def update_user(
    user_id: int,
    payload: UserUpdateAdmin,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin")),
):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if payload.full_name is not None:
        user.full_name = payload.full_name
    if payload.email is not None:
        user.email = payload.email
    if payload.is_active is not None:
        user.is_active = payload.is_active
    if payload.role_name is not None:
        role = db.query(Role).filter(Role.name == payload.role_name).first()
        if not role:
            raise HTTPException(status_code=400, detail="Invalid role_name")
        user.role_id = role.id

    db.add(
        ActivityLog(
            actor_username=admin.username,
            actor_role="admin",
            action="user:update",
            resource=user.username,
            details=json.dumps(payload.model_dump(exclude_unset=True)),
        )
    )
    db.commit()
    db.refresh(user)
    return UserOut(
        id=user.id,
        username=user.username,
        email=user.email,
        full_name=user.full_name,
        role=user.role.name if user.role else "passenger",
        is_active=user.is_active,
        created_at=user.created_at,
    )


@router.get("/admin/roles")
def list_roles(db: Session = Depends(get_db), _admin: User = Depends(require_roles("admin"))):
    roles = db.query(Role).order_by(Role.id.asc()).all()
    return [
        {
            "id": r.id,
            "name": r.name,
            "description": r.description,
            "permissions": json.loads(r.permissions_json),
            "user_count": len(r.users),
        }
        for r in roles
    ]


@router.put("/admin/roles/{role_id}")
def update_role_permissions(
    role_id: int,
    payload: RoleUpdatePermissions,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin")),
):
    role = db.query(Role).filter(Role.id == role_id).first()
    if not role:
        raise HTTPException(status_code=404, detail="Role not found")
    role.permissions_json = json.dumps(payload.permissions)
    if payload.description is not None:
        role.description = payload.description
    db.add(
        ActivityLog(
            actor_username=admin.username,
            actor_role="admin",
            action="role:update",
            resource=role.name,
            details=f"permissions={len(payload.permissions)}",
        )
    )
    db.commit()
    return {"id": role.id, "name": role.name, "permissions": payload.permissions}


# --- System Configuration ---
@router.get("/admin/config")
def get_config(db: Session = Depends(get_db)):
    return get_runtime_config(db)


@router.put("/admin/config")
def update_config(
    payload: ConfigUpdate,
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin")),
):
    updates = payload.model_dump(exclude_unset=True)
    if "active_ml_model" in updates and updates["active_ml_model"] not in ("GradientBoosting", "RandomForest", "LinearRegression"):
        raise HTTPException(status_code=400, detail="Unsupported active_ml_model")

    for k, val in updates.items():
        row = db.query(SystemConfig).filter(SystemConfig.key == k).first()
        if row:
            row.value_json = json.dumps(val)
        else:
            db.add(SystemConfig(key=k, value_json=json.dumps(val)))

    db.add(
        ActivityLog(
            actor_username=admin.username,
            actor_role="admin",
            action="config:update",
            resource="system_configs",
            details=json.dumps(updates),
        )
    )
    db.commit()
    return get_runtime_config(db)


@router.get("/admin/activity")
def get_activity_logs(db: Session = Depends(get_db), _admin: User = Depends(require_roles("admin"))):
    rows = db.query(ActivityLog).order_by(ActivityLog.created_at.desc()).limit(50).all()
    return [
        {
            "id": r.id,
            "actor_username": r.actor_username,
            "actor_role": r.actor_role,
            "action": r.action,
            "resource": r.resource,
            "details": r.details,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]


# --- AI Model Evaluation (Sec. 9.2 & 9.3) ---
@router.get("/evaluation/metrics")
def get_evaluation_metrics(db: Session = Depends(get_db)):
    """Return latest chronological baseline vs ML model evaluation metrics."""
    predictor.ensure_loaded(db)
    return predictor.eval_report


@router.post("/evaluation/run")
def rerun_evaluation(
    db: Session = Depends(get_db),
    admin: User = Depends(require_roles("admin")),
):
    """Re-run chronological train/validation/test training and evaluation pipeline."""
    report = predictor.train_and_evaluate(db)
    db.add(
        ActivityLog(
            actor_username=admin.username,
            actor_role="admin",
            action="ai:evaluate",
            resource="ml_models",
            details=f"Evaluated {report['dataset_summary']['total_records']} records chronologically.",
        )
    )
    db.commit()
    return report


# --- Operator Reports (Sec. 4.2) ---
@router.get("/reports/operator")
def operator_report(
    db: Session = Depends(get_db),
    _user: User = Depends(require_roles("operator", "admin")),
):
    """Aggregate operational KPIs, per-route delay summary, and fleet health."""
    cfg = get_runtime_config(db)
    on_time_thresh = int(cfg["on_time_threshold_sec"])
    slight_thresh = int(cfg["slightly_delayed_threshold_sec"])

    routes = db.query(Route).order_by(Route.route_code.asc()).all()
    buses = db.query(Bus).all()

    route_summaries: List[Dict[str, Any]] = []
    for r in routes:
        r_buses = [b for b in buses if b.current_route_id == r.id]
        avg_delay = round(sum(b.last_observed_delay_sec for b in r_buses) / len(r_buses), 1) if r_buses else 0.0
        avg_speed = round(sum(b.avg_speed_kmh for b in r_buses) / len(r_buses), 1) if r_buses else 0.0
        on_time_cnt = sum(1 for b in r_buses if b.last_observed_delay_sec <= on_time_thresh)
        route_summaries.append(
            {
                "route_id": r.id,
                "route_code": r.route_code,
                "name": r.name,
                "active_buses": len(r_buses),
                "on_time_buses": on_time_cnt,
                "avg_delay_sec": avg_delay,
                "avg_speed_kmh": avg_speed,
                "stops_count": len(r.stops),
            }
        )

    on_time_total = sum(1 for b in buses if b.last_observed_delay_sec <= on_time_thresh)
    slight_total = sum(1 for b in buses if on_time_thresh < b.last_observed_delay_sec <= slight_thresh)
    sig_total = sum(1 for b in buses if b.last_observed_delay_sec > slight_thresh)

    return {
        "fleet_total": len(buses),
        "on_time_count": on_time_total,
        "slightly_delayed_count": slight_total,
        "significantly_delayed_count": sig_total,
        "on_time_rate_pct": round((on_time_total / len(buses)) * 100, 1) if buses else 0.0,
        "gps_healthy_count": sum(1 for b in buses if b.gps_valid),
        "alerts_count": db.query(Notification).count(),
        "route_summaries": route_summaries,
        "gtfs_validation": validate_gtfs_realtime(db),
    }


@router.get("/reports/operator/export")
def export_operator_csv(
    db: Session = Depends(get_db),
    _user: User = Depends(require_roles("operator", "admin")),
):
    """Export fleet & delay status report as downloadable CSV."""
    buses = db.query(Bus).order_by(Bus.bus_number.asc()).all()
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow([
        "bus_number", "registration_plate", "route_code", "status",
        "avg_speed_kmh", "last_observed_delay_sec", "traffic_condition",
        "weather", "gps_valid", "last_gps_at",
    ])
    for b in buses:
        writer.writerow([
            b.bus_number,
            b.registration_plate,
            b.route.route_code if b.route else "",
            b.status,
            b.avg_speed_kmh,
            b.last_observed_delay_sec,
            b.traffic_condition,
            b.weather,
            b.gps_valid,
            b.last_gps_at.isoformat() if b.last_gps_at else "",
        ])
    return Response(
        content=buf.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=smarttransit_fleet_report.csv"},
    )
