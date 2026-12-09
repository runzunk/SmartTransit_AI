# SmartTransit AI — Intelligent Public Bus Transportation Platform

A working full-stack demo of the system proposed in *"SmartTransit AI: Design of an Intelligent Public Bus Transportation Platform Using Arrival-Time and Delay Prediction"* (Shelke S. D., Khule N. G., Kadhikhaye R. V., Bankar Y. S.).

## Implemented Architecture & Features

- **Presentation Layer (3 Applications)**:
  - **Passenger Mobile Application** (`/passenger`): Toggleable mobile viewport, registration/login, bus & route search, live GTFS-RT transit map, segment-based AI ETA predictions with confidence intervals & schedule fallback alerts, planned timetables, and delay notifications.
  - **Transport Operator Web Portal** (`/operator`): Fleet, route, stop, and schedule CRUD management, live delay monitor, traffic/weather/GPS-fault simulation controls, passenger alert publishing, and CSV report export.
  - **Admin Web Dashboard** (`/admin`): User & RBAC management, 6-point GTFS-Realtime data validation monitor, activity audit logs, operational threshold tuning, and chronological ML vs. baseline evaluation dashboard.
- **Backend Layer (Python FastAPI)**:
  - REST APIs (`/api/auth/*`, `/api/buses`, `/api/routes`, `/api/stops`, `/api/schedules`, `/api/predictions/eta`, `/api/predictions/delay`, `/api/gtfs/static`, `/api/gtfs/realtime`, `/api/admin/dashboard`, `/api/evaluation/*`).
  - HMAC-SHA256 JWT authentication and PBKDF2 password hashing with role-based access control (`passenger`, `operator`, `admin`).
- **AI Prediction & Evaluation Module (`scikit-learn`)**:
  - Segment-based ETA prediction ($\text{ETA}_j = t_{\text{now}} + \sum \hat{r}_k + \sum \hat{d}_k$) and delay estimation ($\text{Predicted Delay}_j = \text{Predicted ETA}_j - \text{Scheduled Arrival}_j$).
  - Confidence scoring and automatic fallback to scheduled timetables when GPS telemetry is invalid or stale.
  - Chronological train/validation/test evaluation comparing Scheduled Timetable, Historical Average, Last-Observed-Delay, Linear Regression, Random Forest, and Gradient Boosting using MAE, RMSE, and MAPE, plus missing-data and delayed-feed stress tests.
- **Database Layer (SQLAlchemy ORM)**:
  - Implements `users`, `roles`, `buses`, `routes`, `stops`, `schedules`, `predictions`, `notifications`, plus `historical_observations`, `system_configs`, and `activity_logs`.
  - Supports PostgreSQL via `DATABASE_URL` and defaults to local SQLite (`smarttransit.db`) for zero-setup execution.

## Quick Start

```powershell
python run.py
```

Open your browser at `http://127.0.0.1:8000` (or `http://127.0.0.1:8000/docs` for Swagger API docs).

## Demo Credentials

| Role | Username | Password |
| :--- | :--- | :--- |
| Passenger | `passenger1` | `pass1234` |
| Transport Operator | `operator1` | `oper1234` |
| Administrator | `admin1` | `admin1234` |

## Running Tests

```powershell
python -m unittest discover -s tests -v
```
