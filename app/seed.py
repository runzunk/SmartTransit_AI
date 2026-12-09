"""Initial database seeding for SmartTransit AI demo."""
import json
import random
from datetime import datetime, timedelta, timezone

from sqlalchemy.orm import Session

from app.config import DEFAULT_CONFIG
from app.models import (
    ActivityLog,
    Bus,
    HistoricalObservation,
    Notification,
    Role,
    Route,
    Schedule,
    Stop,
    SystemConfig,
    User,
)
from app.security import hash_password


def seed_database(db: Session) -> None:
    """Populate roles, users, routes, stops, buses, schedules, and historical data if empty."""
    if db.query(Role).count() > 0:
        return

    # 1. Roles (Table III: roles)
    roles = [
        Role(
            name="passenger",
            description="Public transit passenger accessing routes, live tracking, ETAs, and delay alerts.",
            permissions_json=json.dumps(["routes:read", "stops:read", "schedules:read", "predictions:read", "notifications:read"]),
        ),
        Role(
            name="operator",
            description="Transport operator managing buses, routes, stops, schedules, and operational reports.",
            permissions_json=json.dumps([
                "routes:read", "routes:write",
                "stops:read", "stops:write",
                "buses:read", "buses:write",
                "schedules:read", "schedules:write",
                "predictions:read", "notifications:write", "reports:read",
            ]),
        ),
        Role(
            name="admin",
            description="Platform administrator managing users, roles, system configuration, monitoring, and AI evaluation.",
            permissions_json=json.dumps(["*"]),
        ),
    ]
    db.add_all(roles)
    db.flush()
    role_map = {r.name: r.id for r in roles}

    # 2. Users (Table III: users)
    users = [
        User(
            username="passenger1",
            email="aarav.patil@smarttransit.in",
            full_name="Aarav Patil",
            password_hash=hash_password("pass1234"),
            role_id=role_map["passenger"],
        ),
        User(
            username="operator1",
            email="ops.deshmukh@smarttransit.in",
            full_name="Sneha Deshmukh (Fleet Ops)",
            password_hash=hash_password("oper1234"),
            role_id=role_map["operator"],
        ),
        User(
            username="admin1",
            email="admin.khule@smarttransit.in",
            full_name="Nityanand Khule (Admin)",
            password_hash=hash_password("admin1234"),
            role_id=role_map["admin"],
        ),
    ]
    db.add_all(users)
    db.flush()
    operator_user = users[1]

    # 3. Routes & Stops (Table III: routes, stops)
    route_defs = [
        {
            "route_code": "R101",
            "name": "Belhe - Narayangaon - Shivajinagar Express",
            "origin": "Belhe",
            "destination": "Pune Shivajinagar",
            "distance_km": 32.5,
            "color_hex": "#2563eb",
            "stops": [
                ("BEL-01", "Belhe College Gate", 19.1152, 74.1618, 0.0, 35),
                ("BEL-02", "Alephata Chowk", 19.1667, 74.0982, 7.4, 45),
                ("BEL-03", "Narayangaon Stand", 19.1206, 73.9721, 15.2, 50),
                ("BEL-04", "Manchar Bypass", 19.0052, 73.9436, 21.8, 40),
                ("BEL-05", "Chakan Phata", 18.7606, 73.8636, 27.6, 55),
                ("BEL-06", "Shivajinagar Bus Stand", 18.5308, 73.8475, 32.5, 45),
            ],
        },
        {
            "route_code": "R204",
            "name": "Swargate - Deccan - Hinjewadi IT Park",
            "origin": "Swargate",
            "destination": "Hinjewadi Phase II",
            "distance_km": 24.5,
            "color_hex": "#059669",
            "stops": [
                ("SWG-01", "Swargate Depot", 18.5018, 73.8636, 0.0, 40),
                ("DEC-02", "Deccan Gymkhana", 18.5167, 73.8414, 3.8, 45),
                ("UNI-03", "Savitribai Phule Univ", 18.5529, 73.8245, 8.9, 40),
                ("BAN-04", "Baner Phata", 18.5590, 73.7868, 14.4, 35),
                ("WAK-05", "Wakad Bridge", 18.5987, 73.7612, 19.6, 45),
                ("HJD-06", "Hinjewadi Phase II", 18.5913, 73.7185, 24.5, 35),
            ],
        },
        {
            "route_code": "R305",
            "name": "Pune Station - Pimpri-Chinchwad Corridor",
            "origin": "Pune Station",
            "destination": "Nigdi Pradhikaran",
            "distance_km": 19.2,
            "color_hex": "#7c3aed",
            "stops": [
                ("PST-01", "Pune Railway Station", 18.5289, 73.8744, 0.0, 50),
                ("KHD-02", "Khadki Bazaar", 18.5675, 73.8475, 5.4, 35),
                ("DAP-03", "Dapodi Metro Link", 18.5844, 73.8318, 9.2, 40),
                ("PIM-04", "Pimpri Chowk", 18.6279, 73.8009, 14.5, 45),
                ("NIG-05", "Nigdi Pradhikaran", 18.6512, 73.7689, 19.2, 35),
            ],
        },
        {
            "route_code": "R408",
            "name": "Katraj - Swargate - Kothrud Depot",
            "origin": "Katraj",
            "destination": "Kothrud Depot",
            "distance_km": 16.8,
            "color_hex": "#d97706",
            "stops": [
                ("KAT-01", "Katraj Dairy Terminal", 18.4486, 73.8587, 0.0, 40),
                ("BAL-02", "Balajinagar Chowk", 18.4682, 73.8569, 3.6, 35),
                ("SWG-03", "Swargate Corner", 18.5011, 73.8620, 7.9, 50),
                ("NAL-04", "Nal Stop Metro", 18.5067, 73.8291, 12.3, 40),
                ("KOT-05", "Kothrud Bus Depot", 18.5074, 73.8077, 16.8, 35),
            ],
        },
    ]

    created_routes = []
    stops_by_route = {}
    for rdef in route_defs:
        route = Route(
            route_code=rdef["route_code"],
            name=rdef["name"],
            origin=rdef["origin"],
            destination=rdef["destination"],
            distance_km=rdef["distance_km"],
            color_hex=rdef["color_hex"],
            is_active=True,
        )
        db.add(route)
        db.flush()
        created_routes.append(route)
        r_stops = []
        for idx, (code, sname, lat, lon, dist, dwell) in enumerate(rdef["stops"], start=1):
            st = Stop(
                route_id=route.id,
                stop_code=code,
                name=sname,
                sequence_order=idx,
                latitude=lat,
                longitude=lon,
                distance_from_start_km=dist,
                base_dwell_sec=dwell,
            )
            db.add(st)
            r_stops.append(st)
        db.flush()
        stops_by_route[route.id] = r_stops

    # 4. Buses (Table III: buses)
    now = datetime.now(timezone.utc)
    bus_specs = [
        ("ST-101A", "MH-14-ST-1011", 48, created_routes[0], "TRIP-101-01", 2, 0.35, 31.5, 95, "moderate", "clear", True),
        ("ST-101B", "MH-14-ST-1012", 48, created_routes[0], "TRIP-101-02", 4, 0.60, 26.0, 240, "heavy", "clear", True),
        ("ST-204A", "MH-12-ST-2041", 52, created_routes[1], "TRIP-204-01", 2, 0.45, 22.0, 310, "heavy", "rain", True),
        ("ST-204B", "MH-12-ST-2042", 52, created_routes[1], "TRIP-204-02", 1, 0.25, 33.0, 20, "low", "clear", True),
        ("ST-305A", "MH-14-ST-3051", 45, created_routes[2], "TRIP-305-01", 3, 0.50, 28.5, 65, "moderate", "clear", True),
        ("ST-408A", "MH-12-ST-4081", 42, created_routes[3], "TRIP-408-01", 2, 0.30, 19.5, 480, "heavy", "fog", True),
    ]

    created_buses = []
    for num, plate, cap, route, trip_id, seq, prog, spd, delay, traf, weath, gps_ok in bus_specs:
        r_stops = stops_by_route[route.id]
        curr_st = r_stops[seq - 1]
        next_st = r_stops[min(seq, len(r_stops) - 1)]
        lat = curr_st.latitude + (next_st.latitude - curr_st.latitude) * prog
        lon = curr_st.longitude + (next_st.longitude - curr_st.longitude) * prog

        b = Bus(
            bus_number=num,
            registration_plate=plate,
            capacity=cap,
            operator_id=operator_user.id,
            current_route_id=route.id,
            active_trip_id=trip_id,
            status="delayed" if delay > 120 else "active",
            avg_speed_kmh=spd,
            current_lat=round(lat, 6),
            current_lon=round(lon, 6),
            current_stop_seq=seq,
            progress_to_next=prog,
            last_observed_delay_sec=delay,
            traffic_condition=traf,
            weather=weath,
            gps_valid=gps_ok,
            last_gps_at=now,
        )
        db.add(b)
        created_buses.append(b)
    db.flush()

    # 5. Schedules (Table III: schedules) anchored near current time so ETAs/Delays stay realistic
    for b in created_buses:
        r_stops = stops_by_route[b.current_route_id]
        curr_seq = b.current_stop_seq
        curr_stop = r_stops[curr_seq - 1]
        curr_dist = curr_stop.distance_from_start_km

        for st in r_stops:
            delta_km = st.distance_from_start_km - curr_dist
            # Nominal scheduled time at 28 km/h minus current observed delay
            sec_offset = int((delta_km / 28.0) * 3600) - b.last_observed_delay_sec
            arr_dt = now + timedelta(seconds=sec_offset)
            dep_dt = arr_dt + timedelta(seconds=st.base_dwell_sec)
            db.add(
                Schedule(
                    trip_id=b.active_trip_id,
                    route_id=b.current_route_id,
                    bus_id=b.id,
                    stop_id=st.id,
                    scheduled_arrival=arr_dt.strftime("%H:%M:%S"),
                    scheduled_departure=dep_dt.strftime("%H:%M:%S"),
                    day_type="weekend" if now.weekday() >= 5 else "weekday",
                )
            )

    # 6. Historical Observations for chronological ML training & evaluation (14 days, ~1200 rows)
    rng = random.Random(42)
    start_hist = now - timedelta(days=14)
    hist_rows = []
    for step_idx in range(1260):
        obs_time = start_hist + timedelta(minutes=step_idx * 16)
        route = created_routes[step_idx % len(created_routes)]
        r_stops = stops_by_route[route.id]
        stop_idx = rng.randint(1, len(r_stops) - 1)
        target_stop = r_stops[stop_idx]
        prev_stop = r_stops[stop_idx - 1]

        seg_dist = max(0.8, target_stop.distance_from_start_km - prev_stop.distance_from_start_km)
        # Sometimes simulate multi-stop remaining distance
        rem_dist = seg_dist * rng.choice([1.0, 1.0, 1.5, 2.0])
        hour = obs_time.hour
        is_weekend = 1 if obs_time.weekday() >= 5 else 0

        # Peak hour effect (8-11 AM, 5-8 PM)
        is_peak = (8 <= hour <= 11) or (17 <= hour <= 20)
        traffic_level = rng.choices([0, 1, 2], weights=[0.15, 0.40, 0.45] if is_peak and not is_weekend else [0.45, 0.40, 0.15])[0]
        weather_code = rng.choices([0, 1, 2], weights=[0.75, 0.18, 0.07])[0]

        base_speed = {0: 35.0, 1: 26.5, 2: 17.5}[traffic_level]
        if weather_code == 1:
            base_speed *= 0.87
        elif weather_code == 2:
            base_speed *= 0.80
        avg_speed = max(9.0, min(48.0, base_speed + rng.gauss(0, 2.4)))

        hist_travel_sec = (rem_dist / 26.5) * 3600.0
        sched_rem_sec = (rem_dist / 28.0) * 3600.0
        recent_delay_sec = max(-60.0, min(600.0, traffic_level * 120.0 + weather_code * 70.0 + rng.gauss(0, 55.0)))

        # Ground truth travel time driven by speed, distance, traffic, weather, peak hour & recent delay momentum
        true_run_sec = (rem_dist / avg_speed) * 3600.0 + (0.28 * recent_delay_sec) + (45.0 * traffic_level) + (35.0 * weather_code)
        actual_dwell = max(15.0, target_stop.base_dwell_sec + traffic_level * 12.0 + (14.0 if is_peak else 0.0) + rng.gauss(0, 6.0))
        actual_rem_sec = max(35.0, true_run_sec + actual_dwell + rng.gauss(0, 22.0))

        hist_rows.append(
            HistoricalObservation(
                observed_at=obs_time,
                route_id=route.id,
                stop_id=target_stop.id,
                hour_of_day=hour,
                is_weekend=is_weekend,
                remaining_distance_km=round(rem_dist, 2),
                historical_travel_sec=round(hist_travel_sec, 1),
                recent_delay_sec=round(recent_delay_sec, 1),
                avg_speed_kmh=round(avg_speed, 1),
                traffic_level=traffic_level,
                weather_code=weather_code,
                scheduled_remaining_sec=round(sched_rem_sec, 1),
                actual_remaining_sec=round(actual_rem_sec, 1),
                actual_dwell_sec=round(actual_dwell, 1),
            )
        )
    db.bulk_save_objects(hist_rows)

    # 7. Notifications (Table III: notifications)
    db.add_all(
        [
            Notification(
                route_id=created_routes[1].id,
                bus_id=created_buses[2].id,
                title="Peak Hour Congestion on Swargate - Hinjewadi Corridor",
                message="Heavy traffic near University Circle & Baner Phata due to rain. Expect 5-8 min delay on Route R204.",
                severity="warning",
            ),
            Notification(
                route_id=created_routes[3].id,
                bus_id=created_buses[5].id,
                title="Significant Delay: Bus ST-408A (R408)",
                message="Fog and signal congestion near Swargate Corner. AI ETA updated with +8.0 min expected delay.",
                severity="alert",
            ),
            Notification(
                route_id=created_routes[0].id,
                bus_id=created_buses[0].id,
                title="Route R101 Operating Normally",
                message="Belhe - Narayangaon - Shivajinagar Express ST-101A is running within 2 min of schedule.",
                severity="info",
            ),
        ]
    )

    # 8. System Configs & Initial Activity Log
    for k, v in DEFAULT_CONFIG.items():
        db.add(
            SystemConfig(
                key=k,
                value_json=json.dumps(v),
                description=f"Default operational setting for {k}",
            )
        )

    db.add(
        ActivityLog(
            actor_username="system",
            actor_role="system",
            action="platform:initialized",
            resource="smarttransit_db",
            details="Seeded 4 routes, 22 stops, 6 active buses, 3 roles, and 1,260 chronological historical records.",
        )
    )
    db.commit()
