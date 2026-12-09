"""Core transit CRUD endpoints (/api/buses, /api/routes, /api/stops, /api/schedules)."""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import ActivityLog, Bus, Route, Schedule, Stop, User
from app.schemas import (
    BusCreate,
    BusOut,
    BusUpdate,
    RouteCreate,
    RouteOut,
    RouteUpdate,
    ScheduleCreate,
    ScheduleOut,
    StopCreate,
    StopOut,
    StopUpdate,
)
from app.security import require_roles

router = APIRouter(prefix="/api", tags=["Transit Management"])


def _bus_to_out(b: Bus) -> BusOut:
    return BusOut(
        id=b.id,
        bus_number=b.bus_number,
        registration_plate=b.registration_plate,
        capacity=b.capacity,
        operator_id=b.operator_id,
        current_route_id=b.current_route_id,
        route_code=b.route.route_code if b.route else None,
        route_name=b.route.name if b.route else None,
        active_trip_id=b.active_trip_id,
        status=b.status,
        avg_speed_kmh=b.avg_speed_kmh,
        current_lat=b.current_lat,
        current_lon=b.current_lon,
        current_stop_seq=b.current_stop_seq,
        progress_to_next=b.progress_to_next,
        last_observed_delay_sec=b.last_observed_delay_sec,
        traffic_condition=b.traffic_condition,
        weather=b.weather,
        gps_valid=b.gps_valid,
        last_gps_at=b.last_gps_at,
    )


def _stop_to_out(s: Stop) -> StopOut:
    return StopOut(
        id=s.id,
        route_id=s.route_id,
        stop_code=s.stop_code,
        name=s.name,
        sequence_order=s.sequence_order,
        latitude=s.latitude,
        longitude=s.longitude,
        distance_from_start_km=s.distance_from_start_km,
        base_dwell_sec=s.base_dwell_sec,
    )


def _route_to_out(r: Route) -> RouteOut:
    return RouteOut(
        id=r.id,
        route_code=r.route_code,
        name=r.name,
        origin=r.origin,
        destination=r.destination,
        distance_km=r.distance_km,
        color_hex=r.color_hex,
        is_active=r.is_active,
        stops=[_stop_to_out(s) for s in sorted(r.stops, key=lambda x: x.sequence_order)],
    )


# --- Buses ---
@router.get("/buses", response_model=List[BusOut])
def list_buses(
    route_id: Optional[int] = Query(default=None),
    q: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
):
    """List buses with optional route filter and search query."""
    query = db.query(Bus)
    if route_id is not None:
        query = query.filter(Bus.current_route_id == route_id)
    buses = query.order_by(Bus.bus_number.asc()).all()
    if q:
        q_low = q.lower()
        buses = [
            b for b in buses
            if q_low in b.bus_number.lower()
            or q_low in b.registration_plate.lower()
            or (b.route and (q_low in b.route.route_code.lower() or q_low in b.route.name.lower()))
        ]
    return [_bus_to_out(b) for b in buses]


@router.post("/buses", response_model=BusOut, status_code=status.HTTP_201_CREATED)
def create_bus(
    payload: BusCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    if db.query(Bus).filter((Bus.bus_number == payload.bus_number) | (Bus.registration_plate == payload.registration_plate)).first():
        raise HTTPException(status_code=400, detail="Bus number or registration plate already exists")
    lat, lon = None, None
    trip_id = None
    if payload.current_route_id:
        first_stop = db.query(Stop).filter(Stop.route_id == payload.current_route_id).order_by(Stop.sequence_order.asc()).first()
        if first_stop:
            lat, lon = first_stop.latitude, first_stop.longitude
        trip_id = f"TRIP-{payload.bus_number}"

    bus = Bus(
        bus_number=payload.bus_number,
        registration_plate=payload.registration_plate,
        capacity=payload.capacity,
        operator_id=current_user.id,
        current_route_id=payload.current_route_id,
        active_trip_id=trip_id,
        status=payload.status,
        avg_speed_kmh=payload.avg_speed_kmh,
        current_lat=lat,
        current_lon=lon,
    )
    db.add(bus)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="bus:create", resource=payload.bus_number))
    db.commit()
    db.refresh(bus)
    return _bus_to_out(bus)


@router.put("/buses/{bus_id}", response_model=BusOut)
def update_bus(
    bus_id: int,
    payload: BusUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    bus = db.query(Bus).filter(Bus.id == bus_id).first()
    if not bus:
        raise HTTPException(status_code=404, detail="Bus not found")
    for field, val in payload.model_dump(exclude_unset=True).items():
        setattr(bus, field, val)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="bus:update", resource=bus.bus_number))
    db.commit()
    db.refresh(bus)
    return _bus_to_out(bus)


@router.delete("/buses/{bus_id}")
def delete_bus(
    bus_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    bus = db.query(Bus).filter(Bus.id == bus_id).first()
    if not bus:
        raise HTTPException(status_code=404, detail="Bus not found")
    num = bus.bus_number
    db.delete(bus)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="bus:delete", resource=num))
    db.commit()
    return {"deleted": True, "bus_number": num}


# --- Routes ---
@router.get("/routes", response_model=List[RouteOut])
def list_routes(q: Optional[str] = Query(default=None), db: Session = Depends(get_db)):
    routes = db.query(Route).order_by(Route.route_code.asc()).all()
    if q:
        q_low = q.lower()
        routes = [
            r for r in routes
            if q_low in r.route_code.lower()
            or q_low in r.name.lower()
            or q_low in r.origin.lower()
            or q_low in r.destination.lower()
            or any(q_low in s.name.lower() for s in r.stops)
        ]
    return [_route_to_out(r) for r in routes]


@router.post("/routes", response_model=RouteOut, status_code=status.HTTP_201_CREATED)
def create_route(
    payload: RouteCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    if db.query(Route).filter(Route.route_code == payload.route_code).first():
        raise HTTPException(status_code=400, detail="Route code already exists")
    route = Route(**payload.model_dump())
    db.add(route)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="route:create", resource=payload.route_code))
    db.commit()
    db.refresh(route)
    return _route_to_out(route)


@router.put("/routes/{route_id}", response_model=RouteOut)
def update_route(
    route_id: int,
    payload: RouteUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    route = db.query(Route).filter(Route.id == route_id).first()
    if not route:
        raise HTTPException(status_code=404, detail="Route not found")
    for field, val in payload.model_dump(exclude_unset=True).items():
        setattr(route, field, val)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="route:update", resource=route.route_code))
    db.commit()
    db.refresh(route)
    return _route_to_out(route)


@router.delete("/routes/{route_id}")
def delete_route(
    route_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    route = db.query(Route).filter(Route.id == route_id).first()
    if not route:
        raise HTTPException(status_code=404, detail="Route not found")
    code = route.route_code
    db.delete(route)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="route:delete", resource=code))
    db.commit()
    return {"deleted": True, "route_code": code}


# --- Stops ---
@router.get("/stops", response_model=List[StopOut])
def list_stops(route_id: Optional[int] = Query(default=None), db: Session = Depends(get_db)):
    query = db.query(Stop)
    if route_id is not None:
        query = query.filter(Stop.route_id == route_id)
    stops = query.order_by(Stop.route_id.asc(), Stop.sequence_order.asc()).all()
    return [_stop_to_out(s) for s in stops]


@router.post("/stops", response_model=StopOut, status_code=status.HTTP_201_CREATED)
def create_stop(
    payload: StopCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    if db.query(Stop).filter(Stop.stop_code == payload.stop_code).first():
        raise HTTPException(status_code=400, detail="Stop code already exists")
    if not db.query(Route).filter(Route.id == payload.route_id).first():
        raise HTTPException(status_code=404, detail="Route not found")
    stop = Stop(**payload.model_dump())
    db.add(stop)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="stop:create", resource=payload.stop_code))
    db.commit()
    db.refresh(stop)
    return _stop_to_out(stop)


@router.put("/stops/{stop_id}", response_model=StopOut)
def update_stop(
    stop_id: int,
    payload: StopUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    stop = db.query(Stop).filter(Stop.id == stop_id).first()
    if not stop:
        raise HTTPException(status_code=404, detail="Stop not found")
    for field, val in payload.model_dump(exclude_unset=True).items():
        setattr(stop, field, val)
    db.commit()
    db.refresh(stop)
    return _stop_to_out(stop)


@router.delete("/stops/{stop_id}")
def delete_stop(
    stop_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    stop = db.query(Stop).filter(Stop.id == stop_id).first()
    if not stop:
        raise HTTPException(status_code=404, detail="Stop not found")
    db.delete(stop)
    db.commit()
    return {"deleted": True, "stop_id": stop_id}


# --- Schedules ---
@router.get("/schedules", response_model=List[ScheduleOut])
def list_schedules(
    route_id: Optional[int] = Query(default=None),
    bus_id: Optional[int] = Query(default=None),
    db: Session = Depends(get_db),
):
    query = db.query(Schedule)
    if route_id is not None:
        query = query.filter(Schedule.route_id == route_id)
    if bus_id is not None:
        query = query.filter(Schedule.bus_id == bus_id)
    rows = query.order_by(Schedule.route_id.asc(), Schedule.trip_id.asc(), Schedule.id.asc()).all()
    return [
        ScheduleOut(
            id=sch.id,
            trip_id=sch.trip_id,
            route_id=sch.route_id,
            route_code=sch.route.route_code if sch.route else None,
            bus_id=sch.bus_id,
            bus_number=sch.bus.bus_number if sch.bus else None,
            stop_id=sch.stop_id,
            stop_name=sch.stop.name if sch.stop else None,
            stop_sequence=sch.stop.sequence_order if sch.stop else None,
            scheduled_arrival=sch.scheduled_arrival,
            scheduled_departure=sch.scheduled_departure,
            day_type=sch.day_type,
        )
        for sch in rows
    ]


@router.post("/schedules", response_model=ScheduleOut, status_code=status.HTTP_201_CREATED)
def create_schedule(
    payload: ScheduleCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    sch = Schedule(**payload.model_dump())
    db.add(sch)
    db.add(ActivityLog(actor_username=current_user.username, actor_role=current_user.role.name, action="schedule:create", resource=payload.trip_id))
    db.commit()
    db.refresh(sch)
    return ScheduleOut(
        id=sch.id,
        trip_id=sch.trip_id,
        route_id=sch.route_id,
        route_code=sch.route.route_code if sch.route else None,
        bus_id=sch.bus_id,
        bus_number=sch.bus.bus_number if sch.bus else None,
        stop_id=sch.stop_id,
        stop_name=sch.stop.name if sch.stop else None,
        stop_sequence=sch.stop.sequence_order if sch.stop else None,
        scheduled_arrival=sch.scheduled_arrival,
        scheduled_departure=sch.scheduled_departure,
        day_type=sch.day_type,
    )


@router.delete("/schedules/{schedule_id}")
def delete_schedule(
    schedule_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    sch = db.query(Schedule).filter(Schedule.id == schedule_id).first()
    if not sch:
        raise HTTPException(status_code=404, detail="Schedule entry not found")
    db.delete(sch)
    db.commit()
    return {"deleted": True, "schedule_id": schedule_id}
