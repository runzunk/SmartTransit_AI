# SmartTransit mobile

Flutter passenger app for the SmartTransit FastAPI backend. It currently supports
passenger registration/sign-in, viewing routes and buses, and checking predicted
arrival times.

## Run on the Android emulator

1. Start the backend from the repository root:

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

## Run checks and build

```powershell
flutter analyze
flutter test
flutter build apk --release
```

The Android manifest allows cleartext HTTP for local development. Use HTTPS and
remove that allowance before publishing a production build.
