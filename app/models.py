"""SQLAlchemy ORM models matching Table III of the SmartTransit AI manuscript."""
from datetime import datetime, timezone
from sqlalchemy import (
    Boolean,
    Column,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
)
from sqlalchemy.orm import relationship

from app.database import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Role(Base):
    """Access permissions entity (`roles` in Table III)."""
    __tablename__ = "roles"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(32), unique=True, nullable=False, index=True)  # passenger, operator, admin
    description = Column(String(255), nullable=False)
    permissions_json = Column(Text, nullable=False, default="[]")

    users = relationship("User", back_populates="role")


class User(Base):
    """User account details entity (`users` in Table III)."""
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    username = Column(String(64), unique=True, nullable=False, index=True)
    email = Column(String(128), unique=True, nullable=False, index=True)
    full_name = Column(String(128), nullable=False)
    password_hash = Column(String(255), nullable=False)
    role_id = Column(Integer, ForeignKey("roles.id"), nullable=False, index=True)
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    role = relationship("Role", back_populates="users")
    operated_buses = relationship("Bus", back_populates="operator")
    notifications = relationship("Notification", back_populates="user")


class Route(Base):
    """Route details entity (`routes` in Table III)."""
    __tablename__ = "routes"

    id = Column(Integer, primary_key=True, index=True)
    route_code = Column(String(32), unique=True, nullable=False, index=True)
    name = Column(String(160), nullable=False)
    origin = Column(String(100), nullable=False)
    destination = Column(String(100), nullable=False)
    distance_km = Column(Float, nullable=False)
    color_hex = Column(String(16), default="#2563eb", nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)

    stops = relationship("Stop", back_populates="route", order_by="Stop.sequence_order", cascade="all, delete-orphan")
    buses = relationship("Bus", back_populates="route")
    schedules = relationship("Schedule", back_populates="route", cascade="all, delete-orphan")
    predictions = relationship("Prediction", back_populates="route")


class Stop(Base):
    """Stop information entity (`stops` in Table III)."""
    __tablename__ = "stops"
    __table_args__ = (
        Index("ix_stops_route_seq", "route_id", "sequence_order"),
    )

    id = Column(Integer, primary_key=True, index=True)
    route_id = Column(Integer, ForeignKey("routes.id", ondelete="CASCADE"), nullable=False, index=True)
    stop_code = Column(String(32), unique=True, nullable=False, index=True)
    name = Column(String(128), nullable=False)
    sequence_order = Column(Integer, nullable=False)
    latitude = Column(Float, nullable=False)
    longitude = Column(Float, nullable=False)
    distance_from_start_km = Column(Float, nullable=False, default=0.0)
    base_dwell_sec = Column(Integer, nullable=False, default=35)

    route = relationship("Route", back_populates="stops")
    schedules = relationship("Schedule", back_populates="stop", cascade="all, delete-orphan")
    predictions = relationship("Prediction", back_populates="stop")


class Bus(Base):
    """Bus information and live telemetry entity (`buses` in Table III)."""
    __tablename__ = "buses"

    id = Column(Integer, primary_key=True, index=True)
    bus_number = Column(String(32), unique=True, nullable=False, index=True)
    registration_plate = Column(String(32), unique=True, nullable=False)
    capacity = Column(Integer, nullable=False, default=45)
    operator_id = Column(Integer, ForeignKey("users.id"), nullable=True, index=True)
    current_route_id = Column(Integer, ForeignKey("routes.id"), nullable=True, index=True)
    active_trip_id = Column(String(64), nullable=True, index=True)
    status = Column(String(32), nullable=False, default="active")  # active, maintenance, delayed, offline
    avg_speed_kmh = Column(Float, nullable=False, default=28.0)
    current_lat = Column(Float, nullable=True)
    current_lon = Column(Float, nullable=True)
    current_stop_seq = Column(Integer, nullable=False, default=1)
    progress_to_next = Column(Float, nullable=False, default=0.0)  # 0.0..1.0 between seq and seq+1
    last_observed_delay_sec = Column(Integer, nullable=False, default=0)
    traffic_condition = Column(String(32), nullable=False, default="moderate")  # low, moderate, heavy
    weather = Column(String(32), nullable=False, default="clear")  # clear, rain, fog
    gps_valid = Column(Boolean, nullable=False, default=True)
    last_gps_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    operator = relationship("User", back_populates="operated_buses")
    route = relationship("Route", back_populates="buses")
    schedules = relationship("Schedule", back_populates="bus")
    predictions = relationship("Prediction", back_populates="bus")


class Schedule(Base):
    """Planned trip and stop timings entity (`schedules` in Table III)."""
    __tablename__ = "schedules"
    __table_args__ = (
        Index("ix_schedules_trip_stop", "trip_id", "stop_id"),
    )

    id = Column(Integer, primary_key=True, index=True)
    trip_id = Column(String(64), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("routes.id", ondelete="CASCADE"), nullable=False, index=True)
    bus_id = Column(Integer, ForeignKey("buses.id", ondelete="SET NULL"), nullable=True, index=True)
    stop_id = Column(Integer, ForeignKey("stops.id", ondelete="CASCADE"), nullable=False, index=True)
    scheduled_arrival = Column(String(16), nullable=False)    # HH:MM:SS (24h) or dynamic demo ISO
    scheduled_departure = Column(String(16), nullable=False)
    day_type = Column(String(16), nullable=False, default="weekday")  # weekday, weekend

    route = relationship("Route", back_populates="schedules")
    bus = relationship("Bus", back_populates="schedules")
    stop = relationship("Stop", back_populates="schedules")


class Prediction(Base):
    """ETA and delay prediction records entity (`predictions` in Table III)."""
    __tablename__ = "predictions"
    __table_args__ = (
        Index("ix_predictions_bus_stop_created", "bus_id", "stop_id", "created_at"),
    )

    id = Column(Integer, primary_key=True, index=True)
    bus_id = Column(Integer, ForeignKey("buses.id", ondelete="CASCADE"), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("routes.id", ondelete="CASCADE"), nullable=False, index=True)
    stop_id = Column(Integer, ForeignKey("stops.id", ondelete="CASCADE"), nullable=False, index=True)
    trip_id = Column(String(64), nullable=True)
    model_used = Column(String(64), nullable=False)
    predicted_remaining_sec = Column(Integer, nullable=False)
    predicted_eta = Column(DateTime(timezone=True), nullable=False)
    scheduled_arrival = Column(DateTime(timezone=True), nullable=False)
    predicted_delay_sec = Column(Integer, nullable=False)
    delay_category = Column(String(32), nullable=False)  # on_time, slightly_delayed, significantly_delayed
    confidence_score = Column(Float, nullable=False)
    interval_low_sec = Column(Integer, nullable=False)
    interval_high_sec = Column(Integer, nullable=False)
    fallback_to_schedule = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    bus = relationship("Bus", back_populates="predictions")
    route = relationship("Route", back_populates="predictions")
    stop = relationship("Stop", back_populates="predictions")


class Notification(Base):
    """Passenger and system notifications entity (`notifications` in Table III)."""
    __tablename__ = "notifications"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True)
    route_id = Column(Integer, ForeignKey("routes.id", ondelete="SET NULL"), nullable=True, index=True)
    bus_id = Column(Integer, ForeignKey("buses.id", ondelete="SET NULL"), nullable=True, index=True)
    title = Column(String(160), nullable=False)
    message = Column(Text, nullable=False)
    severity = Column(String(24), nullable=False, default="info")  # info, warning, alert
    is_read = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    user = relationship("User", back_populates="notifications")


class HistoricalObservation(Base):
    """Chronological transit records used for training and evaluating AI models (Sec. 6.6 & 9.3)."""
    __tablename__ = "historical_observations"
    __table_args__ = (
        Index("ix_hist_obs_timestamp", "observed_at"),
    )

    id = Column(Integer, primary_key=True, index=True)
    observed_at = Column(DateTime(timezone=True), nullable=False)
    route_id = Column(Integer, ForeignKey("routes.id", ondelete="CASCADE"), nullable=False, index=True)
    stop_id = Column(Integer, ForeignKey("stops.id", ondelete="CASCADE"), nullable=False, index=True)
    hour_of_day = Column(Integer, nullable=False)
    is_weekend = Column(Integer, nullable=False)
    remaining_distance_km = Column(Float, nullable=False)
    historical_travel_sec = Column(Float, nullable=False)
    recent_delay_sec = Column(Float, nullable=False)
    avg_speed_kmh = Column(Float, nullable=False)
    traffic_level = Column(Integer, nullable=False)  # 0=low, 1=moderate, 2=heavy
    weather_code = Column(Integer, nullable=False)   # 0=clear, 1=rain, 2=fog
    scheduled_remaining_sec = Column(Float, nullable=False)
    actual_remaining_sec = Column(Float, nullable=False)
    actual_dwell_sec = Column(Float, nullable=False)


class SystemConfig(Base):
    """Key-value operational configuration managed via Admin Dashboard."""
    __tablename__ = "system_configs"

    key = Column(String(64), primary_key=True)
    value_json = Column(Text, nullable=False)
    description = Column(String(255), nullable=False, default="")
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)


class ActivityLog(Base):
    """System activity monitoring log for Admin Dashboard (Sec. 4.3)."""
    __tablename__ = "activity_logs"

    id = Column(Integer, primary_key=True, index=True)
    actor_username = Column(String(64), nullable=False, default="system")
    actor_role = Column(String(32), nullable=False, default="system")
    action = Column(String(128), nullable=False)
    resource = Column(String(128), nullable=False)
    details = Column(Text, nullable=False, default="")
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
