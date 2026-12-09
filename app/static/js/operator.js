/* Transport Operator Web Portal Logic */

let opRoutes = [];
let opBuses = [];

document.querySelectorAll(".tab-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab-btn").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(btn.dataset.otab).classList.add("active");
  });
});

function checkOpAccess() {
  const user = getStoredUser();
  const allowed = user && (user.role === "operator" || user.role === "admin");
  document.getElementById("op-workspace").style.display = allowed ? "block" : "none";
  document.getElementById("op-login-form").style.display = allowed ? "none" : "grid";
  document.getElementById("op-logout-btn").style.display = user ? "inline-flex" : "none";
  if (allowed) {
    document.getElementById("op-auth-msg").innerHTML =
      `Signed in as <strong>${user.full_name}</strong> (<span class="badge badge-info">${user.role}</span>)`;
    loadOperatorData();
  }
}

document.getElementById("op-demo-btn").addEventListener("click", async () => {
  try {
    await demoLogin("operator1", "oper1234");
    checkOpAccess();
  } catch (err) {
    alert(err.message);
  }
});

document.getElementById("op-logout-btn").addEventListener("click", () => {
  clearAuth();
  checkOpAccess();
});

document.getElementById("op-login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await demoLogin(document.getElementById("op-user").value, document.getElementById("op-pass").value);
    checkOpAccess();
  } catch (err) {
    alert("Sign in failed: " + err.message);
  }
});

async function simAction(action, extra = {}) {
  try {
    await apiFetch("/api/simulator/control", {
      method: "POST",
      body: JSON.stringify({ action, ...extra }),
    });
    await loadOperatorData();
  } catch (err) {
    alert("Simulation error: " + err.message);
  }
}

async function deleteEntity(url) {
  if (!confirm("Delete this record?")) return;
  try {
    await apiFetch(url, { method: "DELETE" });
    await loadOperatorData();
  } catch (err) {
    alert(err.message);
  }
}

async function loadOperatorData() {
  const user = getStoredUser();
  if (!user || (user.role !== "operator" && user.role !== "admin")) return;

  try {
    const [routes, buses, etas, schedules, report] = await Promise.all([
      apiFetch("/api/routes"),
      apiFetch("/api/buses"),
      apiFetch("/api/predictions/eta?persist=false"),
      apiFetch("/api/schedules"),
      apiFetch("/api/reports/operator"),
    ]);
    opRoutes = routes;
    opBuses = buses;

    // KPIs
    document.getElementById("op-kpi-fleet").textContent = report.fleet_total;
    document.getElementById("op-kpi-ontime").textContent = `${report.on_time_rate_pct}%`;
    document.getElementById("op-kpi-delay-split").textContent =
      `${report.on_time_count} on-time / ${report.slightly_delayed_count} slight / ${report.significantly_delayed_count} sig.`;
    document.getElementById("op-kpi-gps").textContent = `${report.gps_healthy_count}/${report.fleet_total}`;
    document.getElementById("op-kpi-alerts").textContent = report.alerts_count;

    renderTransitSvgMap(document.getElementById("op-map"), routes, buses);

    document.getElementById("op-eta-body").innerHTML = etas.map((e) => `
      <tr>
        <td><strong>${e.bus_number}</strong><div class="muted">${e.route_code}</div></td>
        <td>${e.stop_sequence}. ${e.stop_name}</td>
        <td><strong>${formatTimeShort(e.predicted_eta_iso)}</strong><div class="muted">${formatDuration(e.predicted_remaining_sec)}</div></td>
        <td>${delayBadgeHtml(e.delay_category, e.predicted_delay_sec)}</td>
        <td>${Math.round(e.confidence_score * 100)}% ${e.fallback_to_schedule ? '<span class="badge badge-warning">Fallback</span>' : ""}</td>
      </tr>
    `).join("");

    document.getElementById("op-telemetry-body").innerHTML = buses.map((b) => `
      <tr>
        <td><strong>${b.bus_number}</strong><div class="muted mono">${b.registration_plate}</div></td>
        <td>${b.route_code || "-"} (Stop #${b.current_stop_seq})</td>
        <td>${b.avg_speed_kmh} km/h</td>
        <td>
          <select onchange="simAction('set_traffic', {bus_id:${b.id}, traffic_condition:this.value})" style="width:auto; padding:0.25rem;">
            <option value="low" ${b.traffic_condition === "low" ? "selected" : ""}>Low Traffic</option>
            <option value="moderate" ${b.traffic_condition === "moderate" ? "selected" : ""}>Moderate</option>
            <option value="heavy" ${b.traffic_condition === "heavy" ? "selected" : ""}>Heavy Traffic</option>
          </select>
          <select onchange="simAction('set_traffic', {bus_id:${b.id}, weather:this.value})" style="width:auto; padding:0.25rem;">
            <option value="clear" ${b.weather === "clear" ? "selected" : ""}>Clear</option>
            <option value="rain" ${b.weather === "rain" ? "selected" : ""}>Rain</option>
            <option value="fog" ${b.weather === "fog" ? "selected" : ""}>Fog</option>
          </select>
        </td>
        <td>
          ${b.gps_valid
            ? '<span class="badge badge-success">Valid</span>'
            : '<span class="badge badge-danger">GPS Fault</span>'}
        </td>
        <td style="display:flex; gap:0.35rem;">
          ${b.gps_valid
            ? `<button class="btn btn-warning btn-sm" onclick="simAction('inject_gps_fault', {bus_id:${b.id}})">Inject GPS Fault</button>`
            : `<button class="btn btn-success btn-sm" onclick="simAction('clear_gps_fault', {bus_id:${b.id}})">Restore GPS</button>`}
          <button class="btn btn-outline btn-sm" onclick="deleteEntity('/api/buses/${b.id}')">Remove</button>
        </td>
      </tr>
    `).join("");

    // Populate dropdowns
    const routeOpts = routes.map((r) => `<option value="${r.id}">${r.route_code}: ${r.name}</option>`).join("");
    ["new-bus-route", "new-stop-route", "new-sch-route"].forEach((id) => {
      const el = document.getElementById(id);
      const prev = el.value;
      el.innerHTML = routeOpts;
      if (prev) el.value = prev;
    });
    document.getElementById("notif-route").innerHTML = `<option value="">All Routes</option>` + routeOpts;
    document.getElementById("new-sch-bus").innerHTML = buses.map((b) => `<option value="${b.id}">${b.bus_number}</option>`).join("");
    syncScheduleStops();

    // Routes & stops list
    document.getElementById("op-routes-list").innerHTML = routes.map((r) => `
      <div class="card" style="background:#f8fafc;">
        <div class="card-header">
          <div><span class="badge badge-info">${r.route_code}</span> <strong>${r.name}</strong></div>
          <button class="btn btn-outline btn-sm" onclick="deleteEntity('/api/routes/${r.id}')">Delete</button>
        </div>
        <div class="muted" style="margin-bottom:0.4rem;">${r.origin} → ${r.destination} (${r.distance_km} km)</div>
        <div style="font-size:0.82rem;">
          ${(r.stops || []).map((s) => `<span class="badge badge-neutral" style="margin:0.15rem;">${s.sequence_order}. ${s.name}</span>`).join("")}
        </div>
      </div>
    `).join("");

    // Schedules table
    document.getElementById("op-sched-body").innerHTML = schedules.slice(0, 50).map((s) => `
      <tr>
        <td class="mono">${s.trip_id}</td>
        <td>${s.route_code}</td>
        <td>${s.bus_number || "-"}</td>
        <td>${s.stop_sequence || ""}. ${s.stop_name || s.stop_id}</td>
        <td class="mono">${s.scheduled_arrival}</td>
        <td class="mono">${s.scheduled_departure}</td>
        <td><button class="btn btn-outline btn-sm" onclick="deleteEntity('/api/schedules/${s.id}')">Delete</button></td>
      </tr>
    `).join("");

    // Route performance report
    document.getElementById("op-route-report-body").innerHTML = report.route_summaries.map((rs) => `
      <tr>
        <td><strong>${rs.route_code}</strong><div class="muted">${rs.name}</div></td>
        <td>${rs.active_buses}</td>
        <td>${rs.on_time_buses}</td>
        <td>${Math.round(rs.avg_delay_sec)}s</td>
        <td>${rs.avg_speed_kmh} km/h</td>
      </tr>
    `).join("");
  } catch (err) {
    console.error(err);
  }
}

function syncScheduleStops() {
  const rid = Number(document.getElementById("new-sch-route").value);
  const r = opRoutes.find((x) => x.id === rid) || opRoutes[0];
  const stopSel = document.getElementById("new-sch-stop");
  stopSel.innerHTML = (r?.stops || []).map((s) => `<option value="${s.id}">${s.sequence_order}. ${s.name}</option>`).join("");
}

document.getElementById("new-sch-route").addEventListener("change", syncScheduleStops);

document.getElementById("create-bus-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/buses", {
      method: "POST",
      body: JSON.stringify({
        bus_number: document.getElementById("new-bus-num").value,
        registration_plate: document.getElementById("new-bus-plate").value,
        current_route_id: Number(document.getElementById("new-bus-route").value),
        capacity: Number(document.getElementById("new-bus-cap").value),
      }),
    });
    e.target.reset();
    await loadOperatorData();
  } catch (err) { alert(err.message); }
});

document.getElementById("create-route-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/routes", {
      method: "POST",
      body: JSON.stringify({
        route_code: document.getElementById("new-route-code").value,
        name: document.getElementById("new-route-name").value,
        origin: document.getElementById("new-route-orig").value,
        destination: document.getElementById("new-route-dest").value,
        distance_km: Number(document.getElementById("new-route-dist").value),
      }),
    });
    e.target.reset();
    await loadOperatorData();
  } catch (err) { alert(err.message); }
});

document.getElementById("create-stop-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/stops", {
      method: "POST",
      body: JSON.stringify({
        route_id: Number(document.getElementById("new-stop-route").value),
        stop_code: document.getElementById("new-stop-code").value,
        sequence_order: Number(document.getElementById("new-stop-seq").value),
        name: document.getElementById("new-stop-name").value,
        latitude: Number(document.getElementById("new-stop-lat").value),
        longitude: Number(document.getElementById("new-stop-lon").value),
        distance_from_start_km: Number(document.getElementById("new-stop-dist").value),
      }),
    });
    e.target.reset();
    await loadOperatorData();
  } catch (err) { alert(err.message); }
});

document.getElementById("create-sched-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/schedules", {
      method: "POST",
      body: JSON.stringify({
        trip_id: document.getElementById("new-sch-trip").value,
        route_id: Number(document.getElementById("new-sch-route").value),
        bus_id: Number(document.getElementById("new-sch-bus").value),
        stop_id: Number(document.getElementById("new-sch-stop").value),
        scheduled_arrival: document.getElementById("new-sch-arr").value,
        scheduled_departure: document.getElementById("new-sch-dep").value,
      }),
    });
    await loadOperatorData();
  } catch (err) { alert(err.message); }
});

document.getElementById("create-notif-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    const rid = document.getElementById("notif-route").value;
    await apiFetch("/api/notifications", {
      method: "POST",
      body: JSON.stringify({
        route_id: rid ? Number(rid) : null,
        severity: document.getElementById("notif-sev").value,
        title: document.getElementById("notif-title").value,
        message: document.getElementById("notif-msg").value,
      }),
    });
    e.target.reset();
    alert("Notification published to passengers.");
    await loadOperatorData();
  } catch (err) { alert(err.message); }
});

document.getElementById("export-csv-btn").addEventListener("click", async () => {
  try {
    const csvText = await apiFetch("/api/reports/operator/export");
    const blob = new Blob([csvText], { type: "text/csv" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = "smarttransit_fleet_report.csv";
    a.click();
  } catch (err) { alert(err.message); }
});

checkOpAccess();
setInterval(loadOperatorData, 7000);
