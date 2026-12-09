"""Pydantic request and response schemas for SmartTransit AI REST APIs."""
from datetime import datetime
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, Field


# --- Auth & Users ---
class UserRegister(BaseModel):
    username: str = Field(..., min_length=3, max_length=64)
    email: str = Field(..., min_length=5, max_length=128)
    full_name: str = Field(..., min_length=2, max_length=128)
    password: str = Field(..., min_length=6, max_length=128)


class UserLogin(BaseModel):
    username: str
    password: str


class UserCreateAdmin(BaseModel):
    username: str = Field(..., min_length=3, max_length=64)
    email: str = Field(..., min_length=5, max_length=128)
    full_name: str = Field(..., min_length=2, max_length=128)
    password: str = Field(..., min_length=6, max_length=128)
    role_name: str = Field(default="passenger")


class UserUpdateAdmin(BaseModel):
    full_name: Optional[str] = None
    email: Optional[str] = None
    role_name: Optional[str] = None
    is_active: Optional[bool] = None


class UserOut(BaseModel):
    id: int
    username: str
    email: str
    full_name: str
    role: str
    is_active: bool
    created_at: datetime


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


# --- Transit Entities ---
class StopCreate(BaseModel):
    route_id: int
    stop_code: str = Field(..., min_length=2, max_length=32)
    name: str = Field(..., min_length=2, max_length=128)
    sequence_order: int = Field(..., ge=1)
    latitude: float
    longitude: float
    distance_from_start_km: float = Field(default=0.0, ge=0.0)
    base_dwell_sec: int = Field(default=35, ge=5, le=300)


class StopUpdate(BaseModel):
    name: Optional[str] = None
    sequence_order: Optional[int] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    distance_from_start_km: Optional[float] = None
    base_dwell_sec: Optional[int] = None


class StopOut(BaseModel):
    id: int
    route_id: int
    stop_code: str
    name: str
    sequence_order: int
    latitude: float
    longitude: float
    distance_from_start_km: float
    base_dwell_sec: int


class RouteCreate(BaseModel):
    route_code: str = Field(..., min_length=2, max_length=32)
    name: str = Field(..., min_length=3, max_length=160)
    origin: str = Field(..., min_length=2, max_length=100)
    destination: str = Field(..., min_length=2, max_length=100)
    distance_km: float = Field(..., gt=0)
    color_hex: str = Field(default="#2563eb")
    is_active: bool = True


class RouteUpdate(BaseModel):
    name: Optional[str] = None
    origin: Optional[str] = None
    destination: Optional[str] = None
    distance_km: Optional[float] = None
    color_hex: Optional[str] = None
    is_active: Optional[bool] = None


class RouteOut(BaseModel):
    id: int
    route_code: str
    name: str
    origin: str
    destination: str
    distance_km: float
    color_hex: str
    is_active: bool
    stops: List[StopOut] = []


class BusCreate(BaseModel):
    bus_number: str = Field(..., min_length=2, max_length=32)
    registration_plate: str = Field(..., min_length=4, max_length=32)
    capacity: int = Field(default=45, ge=10, le=120)
    current_route_id: Optional[int] = None
    status: str = Field(default="active")
    avg_speed_kmh: float = Field(default=28.0, ge=5.0, le=90.0)


class BusUpdate(BaseModel):
    capacity: Optional[int] = None
    current_route_id: Optional[int] = None
    status: Optional[str] = None
    avg_speed_kmh: Optional[float] = None
    traffic_condition: Optional[str] = None
    weather: Optional[str] = None
    gps_valid: Optional[bool] = None


class BusOut(BaseModel):
    id: int
    bus_number: str
    registration_plate: str
    capacity: int
    operator_id: Optional[int]
    current_route_id: Optional[int]
    route_code: Optional[str] = None
    route_name: Optional[str] = None
    active_trip_id: Optional[str]
    status: str
    avg_speed_kmh: float
    current_lat: Optional[float]
    current_lon: Optional[float]
    current_stop_seq: int
    progress_to_next: float
    last_observed_delay_sec: int
    traffic_condition: str
    weather: str
    gps_valid: bool
    last_gps_at: datetime


class ScheduleCreate(BaseModel):
    trip_id: str = Field(..., min_length=2, max_length=64)
    route_id: int
    bus_id: Optional[int] = None
    stop_id: int
    scheduled_arrival: str
    scheduled_departure: str
    day_type: str = "weekday"


class ScheduleOut(BaseModel):
    id: int
    trip_id: str
    route_id: int
    route_code: Optional[str] = None
    bus_id: Optional[int]
    bus_number: Optional[str] = None
    stop_id: int
    stop_name: Optional[str] = None
    stop_sequence: Optional[int] = None
    scheduled_arrival: str
    scheduled_departure: str
    day_type: str


# --- Predictions ---
class SegmentBreakdown(BaseModel):
    from_stop: str
    to_stop: str
    running_time_sec: int
    dwell_time_sec: int


class ETAPredictionOut(BaseModel):
    bus_id: int
    bus_number: str
    route_id: int
    route_code: str
    stop_id: int
    stop_name: str
    stop_sequence: int
    model_used: str
    remaining_distance_km: float
    predicted_running_sec: int
    predicted_dwell_sec: int
    predicted_remaining_sec: int
    predicted_eta_iso: str
    scheduled_arrival_iso: str
    predicted_delay_sec: int
    delay_category: str
    confidence_score: float
    interval_low_sec: int
    interval_high_sec: int
    fallback_to_schedule: bool
    fallback_reason: Optional[str] = None
    segment_breakdown: List[SegmentBreakdown] = []


class DelayPredictionOut(BaseModel):
    bus_id: int
    bus_number: str
    route_code: str
    stop_id: int
    stop_name: str
    scheduled_arrival_iso: str
    predicted_eta_iso: str
    predicted_delay_sec: int
    predicted_delay_min: float
    delay_category: str
    confidence_score: float
    model_used: str
    fallback_to_schedule: bool


# --- Notifications ---
class NotificationCreate(BaseModel):
    route_id: Optional[int] = None
    bus_id: Optional[int] = None
    title: str = Field(..., min_length=2, max_length=160)
    message: str = Field(..., min_length=2)
    severity: str = Field(default="info")


class NotificationOut(BaseModel):
    id: int
    route_id: Optional[int]
    bus_id: Optional[int]
    title: str
    message: str
    severity: str
    is_read: bool
    created_at: datetime


# --- Admin & Config ---
class ConfigUpdate(BaseModel):
    on_time_threshold_sec: Optional[int] = Field(default=None, ge=30, le=600)
    slightly_delayed_threshold_sec: Optional[int] = Field(default=None, ge=120, le=1800)
    min_confidence_for_ai: Optional[float] = Field(default=None, ge=0.1, le=0.99)
    gtfs_freshness_max_sec: Optional[int] = Field(default=None, ge=15, le=600)
    active_ml_model: Optional[str] = None
    simulation_enabled: Optional[bool] = None
    simulation_speed_multiplier: Optional[float] = Field(default=None, ge=0.25, le=10.0)


class SimulatorControl(BaseModel):
    action: str  # tick, reset, inject_gps_fault, clear_gps_fault, set_traffic
    bus_id: Optional[int] = None
    traffic_condition: Optional[str] = None
    weather: Optional[str] = None


class RoleUpdatePermissions(BaseModel):
    permissions: List[str]
    description: Optional[str] = None
