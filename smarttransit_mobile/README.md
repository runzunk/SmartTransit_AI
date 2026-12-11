# SmartTransit mobile

Flutter client for the SmartTransit FastAPI backend. It supports login and
passenger registration, role-based home screens, routes, buses, ETA predictions,
and service notifications.

The passenger app uses a four-tab live-tracking layout: live ETA predictions,
vehicle positions with stop-by-stop ETAs, planned schedules, and service alerts.
These screens load data from the backend rather than local demo fixtures.

## Run on the Android emulator

1. Start the backend from the repository root. Keep this terminal running; if
   port 8000 is already in use, use the backend that is already running rather
   than starting a second copy.

   ```powershell
   cd D:\SmartTransit_AI
   python run.py
   ```

2. Start an Android emulator and run the app:

   ```powershell
   cd D:\SmartTransit_AI\smarttransit_mobile
   flutter pub get
   flutter run
   ```

The app uses `http://10.0.2.2:8000` by default, which reaches the host computer
from the Android emulator. For a physical device, use the computer's LAN IP and
start the backend bound to the LAN interface:

```powershell
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
```

Replace `192.168.1.20` with the computer's LAN IP. The phone and computer must
be on the same network, and the firewall must allow the backend port.

For a physical Android phone connected over USB, enable USB debugging, accept the
authorization prompt, then run:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

The Android debug build permits local HTTP. Release builds do not enable
cleartext traffic; deploy the API over HTTPS before publishing.

For Flutter web, local `localhost`/`127.0.0.1` origins are enabled for CORS.
Set `SMARTTRANSIT_CORS_ORIGINS` to a comma-separated list of trusted origins
when hosting the web app outside local development.

## Run checks and build

```powershell
flutter analyze
flutter test
flutter build apk --release
```
