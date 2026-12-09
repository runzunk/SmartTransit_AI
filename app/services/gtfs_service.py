"""GTFS Static & GTFS-Realtime feed service with Section 6.5 data validation."""
from datetime import datetime, timezone
from typing import Any, Dict, List

from sqlalchemy.orm import Session

from app.models import Bus, Notification, Route, Schedule, Stop
from app.services.ai_predictor import get_runtime_config


def build_gtfs_static(db: Session) -> Dict[str, Any]:
    """Export GTFS Static-compatible entities (routes, stops, trips, stop_times)."""
    routes = db.query(Route).filter(Route.is_active == True).all()  # noqa: E712
    stops = db.query(Stop).order_by(Stop.route_id.asc(), Stop.sequence_order.asc()).all()
    schedules = db.query(Schedule).order_by(Schedule.trip_id.asc(), Schedule.id.asc()).all()

    trips_seen = {}
    for sch in schedules:
        if sch.trip_id not in trips_seen:
            trips_seen[sch.trip_id] = {
                "trip_id": sch.trip_id,
                "route_id": sch.route_id,
                "service_id": sch.day_type.upper(),
                "bus_id": sch.bus_id,
            }

    return {
        "gtfs_version": "2.0",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "agency": {
            "agency_id": "SMARTTRANSIT_MH",
            "agency_name": "SmartTransit AI Regional & Urban Bus Authority",
            "agency_timezone": "Asia/Kolkata",
        },
        "routes": [
            {
                "route_id": r.route_code,
                "internal_id": r.id,
                "route_short_name": r.route_code,
                "route_long_name": r.name,
                "route_type": 3,  # GTFS Bus
                "route_color": r.color_hex.lstrip("#"),
            }
            for r in routes
        ],
        "stops": [
            {
                "stop_id": s.stop_code,
                "internal_id": s.id,
                "stop_name": s.name,
                "stop_lat": s.latitude,
                "stop_lon": s.longitude,
                "route_id": s.route_id,
                "stop_sequence": s.sequence_order,
            }
            for s in stops
        ],
        "trips": list(trips_seen.values()),
        "stop_times": [
            {
                "trip_id": sch.trip_id,
                "arrival_time": sch.scheduled_arrival,
                "departure_time": sch.scheduled_departure,
                "stop_id": sch.stop_id,
            }
            for sch in schedules
        ],
    }


def validate_gtfs_realtime(db: Session) -> Dict[str, Any]:
    """Run all 6 GTFS-Realtime data validation checks (Sec. 6.5)."""
    cfg = get_runtime_config(db)
    max_fresh_sec = int(cfg.get("gtfs_freshness_max_sec", 90))
    now = datetime.now(timezone.utc)

    buses = db.query(Bus).all()
    routes = {r.id: r for r in db.query(Route).all()}
    stops_by_route: Dict[int, List[Stop]] = {}
    for st in db.query(Stop).all():
        stops_by_route.setdefault(st.route_id, []).append(st)

    schedules_by_trip = set(row[0] for row in db.query(Schedule.trip_id).distinct().all())

    seen_bus_ids = set()
    issues: List[Dict[str, Any]] = []
    valid_vehicles = 0

    for b in buses:
        bus_issues: List[str] = []

        # 1. Timestamp validation
        last_gps = b.last_gps_at
        if last_gps is None:
            bus_issues.append("Missing GPS timestamp")
        else:
            if last_gps.tzinfo is None:
                last_gps = last_gps.replace(tzinfo=timezone.utc)
            if last_gps > now:
                # Allow slight clock skew up to 5s
                if (last_gps - now).total_seconds() > 5:
                    bus_issues.append("Future timestamp anomaly")

        # 2. Route and stop matching
        if b.current_route_id not in routes:
            bus_issues.append("Unmatched route_id")
        else:
            route_stops = stops_by_route.get(b.current_route_id, [])
            valid_seqs = {s.sequence_order for s in route_stops}
            if b.current_stop_seq not in valid_seqs:
                bus_issues.append(f"Invalid stop sequence {b.current_stop_seq}")

        # 3. Duplicate-record check
        if b.id in seen_bus_ids:
            bus_issues.append("Duplicate vehicle record")
        seen_bus_ids.add(b.id)

        # 4. Missing-value detection
        if not b.gps_valid or b.current_lat is None or b.current_lon is None:
            bus_issues.append("Missing/invalid GPS coordinates")

        # 5. Vehicle-position freshness check
        if last_gps is not None:
            age_sec = (now - last_gps).total_seconds()
            if age_sec > max_fresh_sec:
                bus_issues.append(f"Stale vehicle position ({int(age_sec)}s > {max_fresh_sec}s)")

        # 6. Consistency between scheduled and real-time info
        if b.active_trip_id and b.active_trip_id not in schedules_by_trip:
            bus_issues.append(f"Trip {b.active_trip_id} missing from GTFS Static schedules")

        if bus_issues:
            issues.append(
                {
                    "bus_id": b.id,
                    "bus_number": b.bus_number,
                    "route_code": routes[b.current_route_id].route_code if b.current_route_id in routes else None,
                    "checks_failed": bus_issues,
                }
            )
        else:
            valid_vehicles += 1

    total = len(buses)
    return {
        "checked_at": now.isoformat(),
        "total_vehicles": total,
        "valid_vehicles": valid_vehicles,
        "flagged_vehicles": len(issues),
        "freshness_threshold_sec": max_fresh_sec,
        "validation_checks": [
            "Timestamp validation",
            "Route and stop matching",
            "Duplicate-record checks",
            "Missing-value detection",
            "Vehicle-position freshness checks",
            "Schedule-realtime consistency",
        ],
        "issues": issues,
    }


def build_gtfs_realtime(db: Session) -> Dict[str, Any]:
    """Return GTFS-Realtime VehiclePositions, TripUpdates, ServiceAlerts + validation report."""
    now = datetime.now(timezone.utc)
    buses = db.query(Bus).all()
    routes = {r.id: r for r in db.query(Route).all()}
    alerts = db.query(Notification).order_by(Notification.created_at.desc()).limit(10).all()

    vehicle_positions = []
    trip_updates = []

    for b in buses:
        route = routes.get(b.current_route_id)
        last_gps = b.last_gps_at
        if last_gps.tzinfo is None:
            last_gps = last_gps.replace(tzinfo=timezone.utc)
        age_sec = max(0, int((now - last_gps).total_seconds()))

        vehicle_positions.append(
            {
                "id": f"vp_{b.bus_number}",
                "vehicle": {
                    "id": str(b.id),
                    "label": b.bus_number,
                    "license_plate": b.registration_plate,
                },
                "trip": {
                    "trip_id": b.active_trip_id,
                    "route_id": route.route_code if route else None,
                },
                "position": {
                    "latitude": b.current_lat,
                    "longitude": b.current_lon,
                    "speed_mps": round(b.avg_speed_kmh / 3.6, 2),
                },
                "current_stop_sequence": b.current_stop_seq,
                "timestamp": int(last_gps.timestamp()),
                "age_sec": age_sec,
                "gps_valid": b.gps_valid,
            }
        )

        trip_updates.append(
            {
                "id": f"tu_{b.bus_number}",
                "trip": {
                    "trip_id": b.active_trip_id,
                    "route_id": route.route_code if route else None,
                },
                "vehicle_id": b.bus_number,
                "delay_sec": b.last_observed_delay_sec,
                "traffic_condition": b.traffic_condition,
                "weather": b.weather,
                "timestamp": int(now.timestamp()),
            }
        )

    service_alerts = [
        {
            "id": f"alert_{a.id}",
            "header_text": a.title,
            "description_text": a.message,
            "severity_level": a.severity.upper(),
            "route_id": a.route_id,
            "created_at": a.created_at.isoformat(),
        }
        for a in alerts
    ]

    return {
        "header": {
            "gtfs_realtime_version": "2.0",
            "incrementality": "FULL_DATASET",
            "timestamp": int(now.timestamp()),
        },
        "vehicle_positions": vehicle_positions,
        "trip_updates": trip_updates,
        "service_alerts": service_alerts,
        "validation_report": validate_gtfs_realtime(db),
    }
