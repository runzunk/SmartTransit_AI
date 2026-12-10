-- SmartTransit AI schema for Supabase PostgreSQL.
-- Safe to run more than once; mirrors the SQLAlchemy models in app/models.py.

CREATE TABLE IF NOT EXISTS roles (
    id SERIAL NOT NULL PRIMARY KEY,
    name VARCHAR(32) NOT NULL,
    description VARCHAR(255) NOT NULL,
    permissions_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS routes (
    id SERIAL NOT NULL PRIMARY KEY,
    route_code VARCHAR(32) NOT NULL,
    name VARCHAR(160) NOT NULL,
    origin VARCHAR(100) NOT NULL,
    destination VARCHAR(100) NOT NULL,
    distance_km FLOAT NOT NULL,
    color_hex VARCHAR(16) NOT NULL,
    is_active BOOLEAN NOT NULL
);

CREATE TABLE IF NOT EXISTS system_configs (
    key VARCHAR(64) NOT NULL PRIMARY KEY,
    value_json TEXT NOT NULL,
    description VARCHAR(255) NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS activity_logs (
    id SERIAL NOT NULL PRIMARY KEY,
    actor_username VARCHAR(64) NOT NULL,
    actor_role VARCHAR(32) NOT NULL,
    action VARCHAR(128) NOT NULL,
    resource VARCHAR(128) NOT NULL,
    details TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS users (
    id SERIAL NOT NULL PRIMARY KEY,
    username VARCHAR(64) NOT NULL,
    email VARCHAR(128) NOT NULL,
    full_name VARCHAR(128) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role_id INTEGER NOT NULL REFERENCES roles (id),
    is_active BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS stops (
    id SERIAL NOT NULL PRIMARY KEY,
    route_id INTEGER NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    stop_code VARCHAR(32) NOT NULL,
    name VARCHAR(128) NOT NULL,
    sequence_order INTEGER NOT NULL,
    latitude FLOAT NOT NULL,
    longitude FLOAT NOT NULL,
    distance_from_start_km FLOAT NOT NULL,
    base_dwell_sec INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS buses (
    id SERIAL NOT NULL PRIMARY KEY,
    bus_number VARCHAR(32) NOT NULL,
    registration_plate VARCHAR(32) NOT NULL UNIQUE,
    capacity INTEGER NOT NULL,
    operator_id INTEGER REFERENCES users (id),
    current_route_id INTEGER REFERENCES routes (id),
    active_trip_id VARCHAR(64),
    status VARCHAR(32) NOT NULL,
    avg_speed_kmh FLOAT NOT NULL,
    current_lat FLOAT,
    current_lon FLOAT,
    current_stop_seq INTEGER NOT NULL,
    progress_to_next FLOAT NOT NULL,
    last_observed_delay_sec INTEGER NOT NULL,
    traffic_condition VARCHAR(32) NOT NULL,
    weather VARCHAR(32) NOT NULL,
    gps_valid BOOLEAN NOT NULL,
    last_gps_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS historical_observations (
    id SERIAL NOT NULL PRIMARY KEY,
    observed_at TIMESTAMP WITH TIME ZONE NOT NULL,
    route_id INTEGER NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    stop_id INTEGER NOT NULL REFERENCES stops (id) ON DELETE CASCADE,
    hour_of_day INTEGER NOT NULL,
    is_weekend INTEGER NOT NULL,
    remaining_distance_km FLOAT NOT NULL,
    historical_travel_sec FLOAT NOT NULL,
    recent_delay_sec FLOAT NOT NULL,
    avg_speed_kmh FLOAT NOT NULL,
    traffic_level INTEGER NOT NULL,
    weather_code INTEGER NOT NULL,
    scheduled_remaining_sec FLOAT NOT NULL,
    actual_remaining_sec FLOAT NOT NULL,
    actual_dwell_sec FLOAT NOT NULL
);

CREATE TABLE IF NOT EXISTS schedules (
    id SERIAL NOT NULL PRIMARY KEY,
    trip_id VARCHAR(64) NOT NULL,
    route_id INTEGER NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    bus_id INTEGER REFERENCES buses (id) ON DELETE SET NULL,
    stop_id INTEGER NOT NULL REFERENCES stops (id) ON DELETE CASCADE,
    scheduled_arrival VARCHAR(16) NOT NULL,
    scheduled_departure VARCHAR(16) NOT NULL,
    day_type VARCHAR(16) NOT NULL
);

CREATE TABLE IF NOT EXISTS predictions (
    id SERIAL NOT NULL PRIMARY KEY,
    bus_id INTEGER NOT NULL REFERENCES buses (id) ON DELETE CASCADE,
    route_id INTEGER NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    stop_id INTEGER NOT NULL REFERENCES stops (id) ON DELETE CASCADE,
    trip_id VARCHAR(64),
    model_used VARCHAR(64) NOT NULL,
    predicted_remaining_sec INTEGER NOT NULL,
    predicted_eta TIMESTAMP WITH TIME ZONE NOT NULL,
    scheduled_arrival TIMESTAMP WITH TIME ZONE NOT NULL,
    predicted_delay_sec INTEGER NOT NULL,
    delay_category VARCHAR(32) NOT NULL,
    confidence_score FLOAT NOT NULL,
    interval_low_sec INTEGER NOT NULL,
    interval_high_sec INTEGER NOT NULL,
    fallback_to_schedule BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS notifications (
    id SERIAL NOT NULL PRIMARY KEY,
    user_id INTEGER REFERENCES users (id) ON DELETE SET NULL,
    route_id INTEGER REFERENCES routes (id) ON DELETE SET NULL,
    bus_id INTEGER REFERENCES buses (id) ON DELETE SET NULL,
    title VARCHAR(160) NOT NULL,
    message TEXT NOT NULL,
    severity VARCHAR(24) NOT NULL,
    is_read BOOLEAN NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX IF NOT EXISTS ix_roles_id ON roles (id);
CREATE UNIQUE INDEX IF NOT EXISTS ix_roles_name ON roles (name);

CREATE INDEX IF NOT EXISTS ix_routes_id ON routes (id);
CREATE UNIQUE INDEX IF NOT EXISTS ix_routes_route_code ON routes (route_code);

CREATE INDEX IF NOT EXISTS ix_activity_logs_id ON activity_logs (id);

CREATE UNIQUE INDEX IF NOT EXISTS ix_users_username ON users (username);
CREATE UNIQUE INDEX IF NOT EXISTS ix_users_email ON users (email);
CREATE INDEX IF NOT EXISTS ix_users_role_id ON users (role_id);
CREATE INDEX IF NOT EXISTS ix_users_id ON users (id);

CREATE UNIQUE INDEX IF NOT EXISTS ix_stops_stop_code ON stops (stop_code);
CREATE INDEX IF NOT EXISTS ix_stops_route_id ON stops (route_id);
CREATE INDEX IF NOT EXISTS ix_stops_id ON stops (id);
CREATE INDEX IF NOT EXISTS ix_stops_route_seq ON stops (route_id, sequence_order);

CREATE UNIQUE INDEX IF NOT EXISTS ix_buses_bus_number ON buses (bus_number);
CREATE INDEX IF NOT EXISTS ix_buses_current_route_id ON buses (current_route_id);
CREATE INDEX IF NOT EXISTS ix_buses_active_trip_id ON buses (active_trip_id);
CREATE INDEX IF NOT EXISTS ix_buses_operator_id ON buses (operator_id);
CREATE INDEX IF NOT EXISTS ix_buses_id ON buses (id);

CREATE INDEX IF NOT EXISTS ix_hist_obs_timestamp ON historical_observations (observed_at);
CREATE INDEX IF NOT EXISTS ix_historical_observations_stop_id ON historical_observations (stop_id);
CREATE INDEX IF NOT EXISTS ix_historical_observations_route_id ON historical_observations (route_id);
CREATE INDEX IF NOT EXISTS ix_historical_observations_id ON historical_observations (id);

CREATE INDEX IF NOT EXISTS ix_schedules_trip_id ON schedules (trip_id);
CREATE INDEX IF NOT EXISTS ix_schedules_stop_id ON schedules (stop_id);
CREATE INDEX IF NOT EXISTS ix_schedules_bus_id ON schedules (bus_id);
CREATE INDEX IF NOT EXISTS ix_schedules_trip_stop ON schedules (trip_id, stop_id);
CREATE INDEX IF NOT EXISTS ix_schedules_id ON schedules (id);
CREATE INDEX IF NOT EXISTS ix_schedules_route_id ON schedules (route_id);

CREATE INDEX IF NOT EXISTS ix_predictions_id ON predictions (id);
CREATE INDEX IF NOT EXISTS ix_predictions_bus_id ON predictions (bus_id);
CREATE INDEX IF NOT EXISTS ix_predictions_bus_stop_created ON predictions (bus_id, stop_id, created_at);
CREATE INDEX IF NOT EXISTS ix_predictions_stop_id ON predictions (stop_id);
CREATE INDEX IF NOT EXISTS ix_predictions_route_id ON predictions (route_id);

CREATE INDEX IF NOT EXISTS ix_notifications_bus_id ON notifications (bus_id);
CREATE INDEX IF NOT EXISTS ix_notifications_user_id ON notifications (user_id);
CREATE INDEX IF NOT EXISTS ix_notifications_id ON notifications (id);
CREATE INDEX IF NOT EXISTS ix_notifications_route_id ON notifications (route_id);
