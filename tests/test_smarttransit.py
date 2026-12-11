"""End-to-end HTTP, RBAC, GTFS validation, and ML prediction tests (Sec. 9.1)."""
import os
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

import requests

_TEST_DB = Path(tempfile.gettempdir()) / "smarttransit_test.db"


def _free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class SmartTransitIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if _TEST_DB.exists():
            _TEST_DB.unlink()
        cls.port = _free_port()
        cls.base_url = f"http://127.0.0.1:{cls.port}"
        cls.http = requests.Session()
        cls.http.trust_env = False

        env = os.environ.copy()
        env["DATABASE_URL"] = f"sqlite:///{_TEST_DB.as_posix()}"
        cls.proc = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", str(cls.port)],
            cwd=str(Path(__file__).resolve().parent.parent),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )

        deadline = time.time() + 25.0
        while time.time() < deadline:
            if cls.proc.poll() is not None:
                out = cls.proc.stdout.read() if cls.proc.stdout else ""
                raise RuntimeError(f"Uvicorn exited early:\n{out}")
            try:
                r = cls.http.get(f"{cls.base_url}/health", timeout=1.0)
                if r.status_code == 200:
                    return
            except requests.RequestException:
                time.sleep(0.25)
        cls.proc.terminate()
        out = cls.proc.stdout.read() if cls.proc.stdout else ""
        raise RuntimeError(f"Uvicorn test server failed to start in time:\n{out}")

    @classmethod
    def tearDownClass(cls):
        if hasattr(cls, "http"):
            cls.http.close()
        if hasattr(cls, "proc") and cls.proc.poll() is None:
            cls.proc.terminate()
            try:
                cls.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                cls.proc.kill()
        if _TEST_DB.exists():
            try:
                _TEST_DB.unlink()
            except OSError:
                pass

    def _login(self, username: str, password: str) -> str:
        res = self.http.post(
            f"{self.base_url}/api/auth/login",
            json={"username": username, "password": password},
            timeout=5,
        )
        self.assertEqual(res.status_code, 200, res.text)
        return res.json()["access_token"]

    def test_01_ui_pages_and_health(self):
        for path in ("/health", "/", "/passenger", "/operator", "/admin"):
            res = self.http.get(f"{self.base_url}{path}", timeout=5)
            self.assertEqual(res.status_code, 200, f"Failed GET {path}")

    def test_02_auth_and_rbac_enforcement(self):
        pass_token = self._login("passenger1", "pass1234")
        res = self.http.get(
            f"{self.base_url}/api/admin/dashboard",
            headers={"Authorization": f"Bearer {pass_token}"},
            timeout=5,
        )
        self.assertEqual(res.status_code, 403)

        res_bus = self.http.post(
            f"{self.base_url}/api/buses",
            json={"bus_number": "ST-999", "registration_plate": "MH-12-9999", "capacity": 40},
            headers={"Authorization": f"Bearer {pass_token}"},
            timeout=5,
        )
        self.assertEqual(res_bus.status_code, 403)

        op_token = self._login("operator1", "oper1234")
        res_op_adm = self.http.get(
            f"{self.base_url}/api/admin/dashboard",
            headers={"Authorization": f"Bearer {op_token}"},
            timeout=5,
        )
        self.assertEqual(res_op_adm.status_code, 403)

        res_rep = self.http.get(
            f"{self.base_url}/api/reports/operator",
            headers={"Authorization": f"Bearer {op_token}"},
            timeout=5,
        )
        self.assertEqual(res_rep.status_code, 200)
        self.assertGreaterEqual(res_rep.json()["fleet_total"], 6)

    def test_03_eta_delay_and_gps_fallback(self):
        res = self.http.get(f"{self.base_url}/api/predictions/eta", timeout=10)
        self.assertEqual(res.status_code, 200)
        etas = res.json()
        self.assertGreaterEqual(len(etas), 6)
        first = etas[0]
        self.assertIn("predicted_eta_iso", first)
        self.assertIn("predicted_delay_sec", first)
        self.assertFalse(first["fallback_to_schedule"])

        res_delay = self.http.get(f"{self.base_url}/api/predictions/delay", timeout=10)
        self.assertEqual(res_delay.status_code, 200)
        self.assertEqual(len(res_delay.json()), len(etas))

        # Inject GPS fault on bus -> triggers low-confidence schedule fallback (Sec. 7.5)
        op_token = self._login("operator1", "oper1234")
        fault_res = self.http.post(
            f"{self.base_url}/api/simulator/control",
            json={"action": "inject_gps_fault", "bus_id": first["bus_id"]},
            headers={"Authorization": f"Bearer {op_token}"},
            timeout=5,
        )
        self.assertEqual(fault_res.status_code, 200)

        fb_res = self.http.get(f"{self.base_url}/api/predictions/eta?bus_id={first['bus_id']}", timeout=5)
        self.assertEqual(fb_res.status_code, 200)
        fb_item = fb_res.json()[0]
        self.assertTrue(fb_item["fallback_to_schedule"])
        self.assertLess(fb_item["confidence_score"], 0.55)

        # GTFS validation should flag that vehicle
        val_res = self.http.get(f"{self.base_url}/api/gtfs/validate", timeout=5)
        self.assertEqual(val_res.status_code, 200)
        self.assertGreaterEqual(val_res.json()["flagged_vehicles"], 1)

        # Restore GPS fault
        self.http.post(
            f"{self.base_url}/api/simulator/control",
            json={"action": "clear_gps_fault", "bus_id": first["bus_id"]},
            headers={"Authorization": f"Bearer {op_token}"},
            timeout=5,
        )

    def test_04_gtfs_feeds_and_chronological_ml_evaluation(self):
        gtfs_static = self.http.get(f"{self.base_url}/api/gtfs/static", timeout=5)
        self.assertEqual(gtfs_static.status_code, 200)
        self.assertGreaterEqual(len(gtfs_static.json()["routes"]), 4)

        gtfs_rt = self.http.get(f"{self.base_url}/api/gtfs/realtime", timeout=5)
        self.assertEqual(gtfs_rt.status_code, 200)
        self.assertIn("vehicle_positions", gtfs_rt.json())

        adm_token = self._login("admin1", "admin1234")
        eval_res = self.http.post(
            f"{self.base_url}/api/evaluation/run",
            headers={"Authorization": f"Bearer {adm_token}"},
            timeout=15,
        )
        self.assertEqual(eval_res.status_code, 200)
        report = eval_res.json()
        methods = {m["method"]: m for m in report["comparison"]}
        self.assertIn("Scheduled Timetable (Baseline 1)", methods)
        self.assertIn("GradientBoosting", methods)
        self.assertLess(
            methods["GradientBoosting"]["mae_sec"],
            methods["Scheduled Timetable (Baseline 1)"]["mae_sec"],
        )

    def test_05_flutter_web_cors_preflight(self):
        response = self.http.options(
            f"{self.base_url}/api/routes",
            headers={
                "Origin": "http://localhost:5000",
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Headers": "authorization",
            },
            timeout=5,
        )
        self.assertEqual(response.status_code, 200, response.text)
        self.assertEqual(
            response.headers.get("access-control-allow-origin"),
            "http://localhost:5000",
        )


if __name__ == "__main__":
    unittest.main()
