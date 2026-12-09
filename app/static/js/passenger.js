/* Passenger Mobile Application Logic */

let cachedRoutes = [];
let cachedBuses = [];

function updateAuthBanner() {
  const user = getStoredUser();
  const statusEl = document.getElementById("passenger-auth-status");
  const logoutBtn = document.getElementById("logout-btn");
  if (user) {
    statusEl.innerHTML = `Signed in as <strong>${user.full_name}</strong> (<span class="mono">${user.username}</span> &bull; Role: <span class="badge badge-info">${user.role}</span>)`;
    logoutBtn.style.display = "inline-flex";
  } else {
    statusEl.textContent = "Not signed in (Public transit info visible; sign in for personalized passenger session)";
    logoutBtn.style.display = "none";
  }
}

document.querySelectorAll(".mobile-nav-item").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".mobile-nav-item").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(btn.dataset.ptab).classList.add("active");
  });
});

document.getElementById("toggle-frame-btn").addEventListener("click", () => {
  const shell = document.getElementById("mobile-shell");
  shell.classList.toggle("expanded");
  document.getElementById("toggle-frame-btn").textContent =
    shell.classList.contains("expanded") ? "Switch to Mobile View" : "Toggle Expanded View";
});

document.getElementById("open-auth-btn").addEventListener("click", () => {
  const panel = document.getElementById("auth-panel");
  panel.style.display = panel.style.display === "none" ? "block" : "none";
});

document.getElementById("demo-passenger-btn").addEventListener("click", async () => {
  try {
    await demoLogin("passenger1", "pass1234");
    updateAuthBanner();
    document.getElementById("auth-panel").style.display = "none";
  } catch (err) {
    alert(err.message);
  }
});

document.getElementById("logout-btn").addEventListener("click", () => {
  clearAuth();
  updateAuthBanner();
});

document.getElementById("login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await demoLogin(document.getElementById("login-user").value, document.getElementById("login-pass").value);
    updateAuthBanner();
    document.getElementById("auth-panel").style.display = "none";
  } catch (err) {
    alert("Login failed: " + err.message);
  }
});

document.getElementById("register-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    const res = await apiFetch("/api/auth/register", {
      method: "POST",
      body: JSON.stringify({
        full_name: document.getElementById("reg-name").value,
        username: document.getElementById("reg-user").value,
        email: document.getElementById("reg-email").value,
        password: document.getElementById("reg-pass").value,
      }),
    });
    setAuth(res.access_token, res.user);
    updateAuthBanner();
    document.getElementById("auth-panel").style.display = "none";
  } catch (err) {
    alert("Registration failed: " + err.message);
  }
});

function populateStopDropdown(routeId) {
  const stopSel = document.getElementById("stop-filter");
  stopSel.innerHTML = `<option value="">Next Upcoming Stop</option>`;
  const r = cachedRoutes.find((x) => x.id === Number(routeId));
  if (r) {
    (r.stops || []).forEach((s) => {
      stopSel.innerHTML += `<option value="${s.id}">${s.sequence_order}. ${s.name}</option>`;
    });
  }
}

async function loadInitialMetadata() {
  cachedRoutes = await apiFetch("/api/routes");
  const rf = document.getElementById("route-filter");
  const mf = document.getElementById("map-route-select");
  const sf = document.getElementById("sched-route-select");

  [rf, mf, sf].forEach((sel) => {
    const prev = sel.value;
    sel.innerHTML = `<option value="">All Routes</option>`;
    cachedRoutes.forEach((r) => {
      sel.innerHTML += `<option value="${r.id}">${r.route_code}: ${r.origin} → ${r.destination}</option>`;
    });
    sel.value = prev;
  });
}

async function refreshEtas() {
  const routeId = document.getElementById("route-filter").value;
  const stopId = document.getElementById("stop-filter").value;
  const searchQ = document.getElementById("search-input").value.trim().toLowerCase();

  let url = "/api/predictions/eta?persist=false";
  if (routeId) url += `&route_id=${routeId}`;
  if (stopId) url += `&stop_id=${stopId}`;

  const [etas, buses] = await Promise.all([apiFetch(url), apiFetch("/api/buses")]);
  cachedBuses = buses;

  // Populate bus selector in Map tab
  const busSel = document.getElementById("bus-detail-select");
  const prevBus = busSel.value;
  busSel.innerHTML = buses.map((b) => `<option value="${b.id}">${b.bus_number} (${b.route_code || "-"})</option>`).join("");
  if (prevBus && buses.some((b) => String(b.id) === prevBus)) busSel.value = prevBus;

  const filtered = etas.filter((e) => {
    if (!searchQ) return true;
    const routeObj = cachedRoutes.find((r) => r.id === e.route_id);
    const routeMatch = routeObj && (
      routeObj.name.toLowerCase().includes(searchQ) ||
      routeObj.origin.toLowerCase().includes(searchQ) ||
      routeObj.destination.toLowerCase().includes(searchQ) ||
      (routeObj.stops || []).some((s) => s.name.toLowerCase().includes(searchQ))
    );
    return (
      e.bus_number.toLowerCase().includes(searchQ) ||
      e.route_code.toLowerCase().includes(searchQ) ||
      e.stop_name.toLowerCase().includes(searchQ) ||
      routeMatch
    );
  });

  const listEl = document.getElementById("eta-cards-list");
  if (filtered.length === 0) {
    listEl.innerHTML = `<div class="card muted">No matching buses or stops found.</div>`;
  } else {
    listEl.innerHTML = filtered.map((e) => {
      const busObj = buses.find((b) => b.id === e.bus_id);
      const fallbackBanner = e.fallback_to_schedule
        ? `<div class="alert-banner warning" style="margin:0.5rem 0 0; padding:0.45rem 0.65rem;">
             <strong>Low Confidence Fallback:</strong> ${e.fallback_reason || "Using scheduled arrival"}
           </div>`
        : "";
      return `
        <div class="card">
          <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:0.5rem;">
            <div>
              <span class="badge badge-info">${e.route_code}</span>
              <strong style="margin-left:0.35rem;">Bus ${e.bus_number}</strong>
              <div class="muted" style="margin-top:0.2rem;">Target Stop: <strong>${e.stop_sequence}. ${e.stop_name}</strong> (${e.remaining_distance_km} km away)</div>
            </div>
            ${delayBadgeHtml(e.delay_category, e.predicted_delay_sec)}
          </div>

          <div style="display:grid; grid-template-columns: repeat(3, 1fr); gap:0.5rem; margin-top:0.75rem; background:#f8fafc; padding:0.6rem; border-radius:8px;">
            <div>
              <div class="kpi-label" style="font-size:0.7rem;">Predicted ETA</div>
              <div style="font-weight:800; font-size:1rem;">${formatTimeShort(e.predicted_eta_iso)}</div>
              <div class="muted" style="font-size:0.75rem;">in ${formatDuration(e.predicted_remaining_sec)}</div>
            </div>
            <div>
              <div class="kpi-label" style="font-size:0.7rem;">Scheduled</div>
              <div style="font-weight:700; font-size:0.95rem;">${formatTimeShort(e.scheduled_arrival_iso)}</div>
              <div class="muted" style="font-size:0.75rem;">${busObj ? busObj.traffic_condition : "-"} traffic</div>
            </div>
            <div>
              <div class="kpi-label" style="font-size:0.7rem;">Confidence</div>
              <div style="font-weight:700; font-size:0.95rem;">${Math.round(e.confidence_score * 100)}%</div>
              <div class="muted" style="font-size:0.75rem;">${formatDuration(e.interval_low_sec)}–${formatDuration(e.interval_high_sec)}</div>
            </div>
          </div>
          <div class="muted" style="margin-top:0.45rem; font-size:0.76rem;">
            Model: <span class="mono">${e.model_used}</span> &bull; Run: ${formatDuration(e.predicted_running_sec)} &bull; Dwell: ${formatDuration(e.predicted_dwell_sec)}
          </div>
          ${fallbackBanner}
        </div>
      `;
    }).join("");
  }

  // Update map & stop timeline
  const mapRouteId = document.getElementById("map-route-select").value;
  renderTransitSvgMap(document.getElementById("passenger-map"), cachedRoutes, cachedBuses, mapRouteId || null);
  await refreshBusStopTimeline();
}

async function refreshBusStopTimeline() {
  const busId = document.getElementById("bus-detail-select").value;
  if (!busId) return;
  try {
    const items = await apiFetch(`/api/predictions/route-stops?bus_id=${busId}`);
    const el = document.getElementById("stop-timeline-list");
    el.innerHTML = items.map((item) => `
      <div style="display:flex; justify-content:space-between; align-items:center; padding:0.55rem 0; border-bottom:1px solid #e2e8f0;">
        <div>
          <strong>${item.stop_sequence}. ${item.stop_name}</strong>
          <div class="muted" style="font-size:0.78rem;">
            ${item.remaining_distance_km} km &bull; ETA ${formatTimeShort(item.predicted_eta_iso)} (Sched ${formatTimeShort(item.scheduled_arrival_iso)})
          </div>
        </div>
        <div style="text-align:right;">
          <div style="font-weight:700;">${formatDuration(item.predicted_remaining_sec)}</div>
          ${delayBadgeHtml(item.delay_category, item.predicted_delay_sec)}
        </div>
      </div>
    `).join("");
  } catch (err) {
    console.error(err);
  }
}

async function refreshSchedulesAndAlerts() {
  const routeId = document.getElementById("sched-route-select").value;
  const scheds = await apiFetch(`/api/schedules${routeId ? `?route_id=${routeId}` : ""}`);
  document.getElementById("passenger-sched-body").innerHTML = scheds.slice(0, 40).map((s) => `
    <tr>
      <td class="mono">${s.trip_id}</td>
      <td><strong>${s.route_code}</strong><div class="muted">${s.bus_number || "-"}</div></td>
      <td>${s.stop_sequence || ""}. ${s.stop_name || s.stop_id}</td>
      <td class="mono">${s.scheduled_arrival} / ${s.scheduled_departure}</td>
    </tr>
  `).join("");

  const alerts = await apiFetch("/api/notifications");
  document.getElementById("passenger-alerts-list").innerHTML = alerts.map((a) => `
    <div class="alert-banner ${a.severity === "alert" ? "danger" : a.severity === "warning" ? "warning" : "info"}">
      <div style="display:flex; justify-content:space-between; gap:0.5rem;">
        <strong>${a.title}</strong>
        <span class="muted" style="font-size:0.75rem;">${formatTimeShort(a.created_at)}</span>
      </div>
      <div style="margin-top:0.25rem;">${a.message}</div>
    </div>
  `).join("") || `<div class="card muted">No active transit alerts.</div>`;
}

document.getElementById("route-filter").addEventListener("change", (e) => {
  populateStopDropdown(e.target.value);
  refreshEtas();
});
document.getElementById("stop-filter").addEventListener("change", refreshEtas);
document.getElementById("search-input").addEventListener("input", refreshEtas);
document.getElementById("map-route-select").addEventListener("change", refreshEtas);
document.getElementById("bus-detail-select").addEventListener("change", refreshBusStopTimeline);
document.getElementById("sched-route-select").addEventListener("change", refreshSchedulesAndAlerts);

(async () => {
  updateAuthBanner();
  await loadInitialMetadata();
  await refreshEtas();
  await refreshSchedulesAndAlerts();
  setInterval(async () => {
    await refreshEtas();
    await refreshSchedulesAndAlerts();
  }, 6000);
})();
