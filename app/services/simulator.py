"""Live transit simulator to demonstrate real-time GTFS-RT tracking and ETA updates."""
import random
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

from sqlalchemy.orm import Session

from app.models import ActivityLog, Bus, Notification, Stop
from app.services.ai_predictor import get_runtime_config


def advance_simulation(db: Session, steps: int = 1) -> Dict[str, Any]:
    """Advance active buses along their route stops and update telemetry."""
    cfg = get_runtime_config(db)
    speed_mult = float(cfg.get("simulation_speed_multiplier", 1.0))
    now = datetime.now(timezone.utc)
    updated_buses = 0
    new_alerts = 0

    buses = db.query(Bus).filter(Bus.status.in_(["active", "delayed"])).all()
    for bus in buses:
        if not bus.current_route_id or not bus.gps_valid:
            continue

        stops = (
            db.query(Stop)
            .filter(Stop.route_id == bus.current_route_id)
            .order_by(Stop.sequence_order.asc())
            .all()
        )
        if len(stops) < 2:
            continue

        stop_by_seq = {s.sequence_order: s for s in stops}
        max_seq = stops[-1].sequence_order

        # Speed affected by traffic & weather
        base_speed = 30.0
        if bus.traffic_condition == "heavy":
            base_speed = 16.0
        elif bus.traffic_condition == "moderate":
            base_speed = 25.0
        elif bus.traffic_condition == "low":
            base_speed = 36.0

        if bus.weather == "rain":
            base_speed *= 0.85
        elif bus.weather == "fog":
            base_speed *= 0.78

        bus.avg_speed_kmh = round(max(10.0, min(50.0, base_speed + random.uniform(-2.5, 2.5))), 1)

        for _ in range(steps):
            delta_progress = 0.14 * speed_mult * (bus.avg_speed_kmh / 28.0)
            bus.progress_to_next += delta_progress
            if bus.progress_to_next >= 1.0:
                bus.progress_to_next = 0.0
                if bus.current_stop_seq < max_seq:
                    bus.current_stop_seq += 1
                else:
                    # Loop back to start of route for continuous demo
                    bus.current_stop_seq = 1
                    bus.last_observed_delay_sec = max(0, int(random.gauss(60, 45)))

            # Slight delay drift under heavy traffic
            prev_delay = bus.last_observed_delay_sec
            if bus.traffic_condition == "heavy":
                bus.last_observed_delay_sec = min(720, bus.last_observed_delay_sec + random.randint(5, 22))
            elif bus.traffic_condition == "low":
                bus.last_observed_delay_sec = max(-45, bus.last_observed_delay_sec - random.randint(5, 18))
            else:
                bus.last_observed_delay_sec = max(-30, min(480, bus.last_observed_delay_sec + random.randint(-10, 12)))

            # Trigger automatic delay alert if crossing threshold
            slight_thresh = int(cfg.get("slightly_delayed_threshold_sec", 420))
            if prev_delay <= slight_thresh < bus.last_observed_delay_sec:
                notif = Notification(
                    route_id=bus.current_route_id,
                    bus_id=bus.id,
                    title=f"Significant Delay Alert: Bus {bus.bus_number}",
                    message=(
                        f"Bus {bus.bus_number} is experiencing {bus.traffic_condition} traffic "
                        f"({bus.weather} weather). Current delay is +{round(bus.last_observed_delay_sec / 60, 1)} min."
                    ),
                    severity="alert",
                )
                db.add(notif)
                new_alerts += 1

        # Interpolate GPS lat/lon between current stop and next stop
        curr_stop = stop_by_seq.get(bus.current_stop_seq, stops[0])
        next_stop = stop_by_seq.get(bus.current_stop_seq + 1, stops[0])
        t = max(0.0, min(1.0, bus.progress_to_next))
        bus.current_lat = round(curr_stop.latitude + (next_stop.latitude - curr_stop.latitude) * t, 6)
        bus.current_lon = round(curr_stop.longitude + (next_stop.longitude - curr_stop.longitude) * t, 6)
        bus.last_gps_at = now
        bus.status = "delayed" if bus.last_observed_delay_sec > int(cfg.get("on_time_threshold_sec", 120)) else "active"
        updated_buses += 1

    db.commit()
    return {
        "ticked_at": now.isoformat(),
        "updated_buses": updated_buses,
        "new_alerts": new_alerts,
    }


def apply_simulator_control(
    db: Session,
    action: str,
    bus_id: int | None = None,
    traffic_condition: str | None = None,
    weather: str | None = None,
    actor: str = "admin",
) -> Dict[str, Any]:
    """Execute manual simulation controls (fault injection, traffic override, tick)."""
    if action == "tick":
        return advance_simulation(db, steps=1)

    target_buses = db.query(Bus).filter(Bus.id == bus_id).all() if bus_id else db.query(Bus).all()
    if not target_buses:
        return {"status": "no_matching_buses"}

    now = datetime.now(timezone.utc)
    for b in target_buses:
        if action == "inject_gps_fault":
            b.gps_valid = False
            b.last_gps_at = now - timedelta(minutes=6)
        elif action == "clear_gps_fault":
            b.gps_valid = True
            b.last_gps_at = now
        elif action == "set_traffic":
            if traffic_condition in ("low", "moderate", "heavy"):
                b.traffic_condition = traffic_condition
            if weather in ("clear", "rain", "fog"):
                b.weather = weather
        elif action == "reset":
            b.gps_valid = True
            b.last_gps_at = now
            b.current_stop_seq = 1
            b.progress_to_next = 0.15
            b.traffic_condition = "moderate"
            b.weather = "clear"
            b.last_observed_delay_sec = 45
            b.status = "active"

    db.add(
        ActivityLog(
            actor_username=actor,
            actor_role="admin",
            action=f"simulator:{action}",
            resource=f"bus:{bus_id or 'all'}",
            details=f"traffic={traffic_condition}, weather={weather}",
        )
    )
    db.commit()
    return {"status": "ok", "action": action, "affected_buses": len(target_buses)}
