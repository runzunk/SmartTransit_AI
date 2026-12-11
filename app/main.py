"""FastAPI entry point for SmartTransit AI platform."""
import asyncio
import os
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates

from app.database import Base, SessionLocal, engine
from app.routers import admin, auth, gtfs, notifications, predictions, transit
from app.seed import seed_database
from app.services.ai_predictor import get_runtime_config, predictor
from app.services.simulator import advance_simulation

APP_DIR = Path(__file__).resolve().parent
templates = Jinja2Templates(directory=str(APP_DIR / "templates"))


async def _simulation_loop():
    """Background loop advancing active buses when simulation_enabled is true."""
    while True:
        await asyncio.sleep(6)
        db = SessionLocal()
        try:
            cfg = get_runtime_config(db)
            if cfg.get("simulation_enabled", True):
                advance_simulation(db, steps=1)
        except Exception:
            pass
        finally:
            db.close()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        seed_database(db)
        predictor.ensure_loaded(db)
    finally:
        db.close()

    sim_task = asyncio.create_task(_simulation_loop())
    try:
        yield
    finally:
        sim_task.cancel()
        try:
            await sim_task
        except asyncio.CancelledError:
            pass


app = FastAPI(
    title="SmartTransit AI",
    description="Intelligent Public Bus Transportation Platform Using Arrival-Time and Delay Prediction",
    version="1.0.0",
    lifespan=lifespan,
)

cors_origins = [
    origin.strip()
    for origin in os.getenv("SMARTTRANSIT_CORS_ORIGINS", "").split(",")
    if origin.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["Authorization", "Content-Type", "Accept"],
)

app.mount("/static", StaticFiles(directory=str(APP_DIR / "static")), name="static")

app.include_router(auth.router)
app.include_router(transit.router)
app.include_router(predictions.router)
app.include_router(gtfs.router)
app.include_router(notifications.router)
app.include_router(admin.router)


@app.get("/health")
def health_check():
    return {"status": "ok", "service": "SmartTransit AI"}


@app.get("/", response_class=HTMLResponse)
def landing_page(request: Request):
    return templates.TemplateResponse(request, "index.html")


@app.get("/passenger", response_class=HTMLResponse)
def passenger_app(request: Request):
    return templates.TemplateResponse(request, "passenger.html")


@app.get("/operator", response_class=HTMLResponse)
def operator_portal(request: Request):
    return templates.TemplateResponse(request, "operator.html")


@app.get("/admin", response_class=HTMLResponse)
def admin_dashboard_page(request: Request):
    return templates.TemplateResponse(request, "admin.html")
