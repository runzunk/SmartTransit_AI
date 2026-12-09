/* Shared SmartTransit AI client helpers, auth state, and SVG Transit Map */

const TOKEN_KEY = "smarttransit_token";
const USER_KEY = "smarttransit_user";

function getToken() {
  return localStorage.getItem(TOKEN_KEY);
}

function getStoredUser() {
  try {
    const raw = localStorage.getItem(USER_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

function setAuth(token, user) {
  localStorage.setItem(TOKEN_KEY, token);
  localStorage.setItem(USER_KEY, JSON.stringify(user));
}

function clearAuth() {
  localStorage.removeItem(TOKEN_KEY);
  localStorage.removeItem(USER_KEY);
}

async function apiFetch(url, options = {}) {
  const headers = { ...(options.headers || {}) };
  if (!(options.body instanceof FormData) && !headers["Content-Type"]) {
    headers["Content-Type"] = "application/json";
  }
  const token = getToken();
  if (token) {
    headers["Authorization"] = `Bearer ${token}`;
  }
  const res = await fetch(url, { ...options, headers });
  if (!res.ok) {
    let detail = `HTTP ${res.status}`;
    try {
      const errData = await res.json();
      detail = errData.detail || JSON.stringify(errData);
    } catch {
      // ignore
    }
    throw new Error(detail);
  }
  const ct = res.headers.get("content-type") || "";
  if (ct.includes("application/json")) {
    return res.json();
  }
  return res.text();
}

async function demoLogin(username, password) {
  const data = await apiFetch("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ username, password }),
  });
  setAuth(data.access_token, data.user);
  return data.user;
}

function formatTimeShort(isoStr) {
  if (!isoStr) return "-";
  const d = new Date(isoStr);
  return d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" });
}

function formatDuration(sec) {
  if (sec === null || sec === undefined) return "-";
  const abs = Math.abs(Math.round(sec));
  const m = Math.floor(abs / 60);
  const s = abs % 60;
  if (m === 0) return `${s}s`;
  return `${m}m ${s}s`;
}

function delayBadgeHtml(category, delaySec) {
  const labels = {
    on_time: "On Time",
    slightly_delayed: "Slightly Delayed",
    significantly_delayed: "Significantly Delayed",
  };
  const label = labels[category] || category;
  const sign = delaySec >= 0 ? "+" : "-";
  const minVal = (Math.abs(delaySec) / 60).toFixed(1);
  return `<span class="badge badge-${category}">${label} (${sign}${minVal}m)</span>`;
}

function renderTransitSvgMap(svgEl, routes, buses, selectedRouteId = null) {
  if (!svgEl) return;
  const allPoints = [];
  routes.forEach((r) => {
    if (selectedRouteId && r.id !== Number(selectedRouteId)) return;
    (r.stops || []).forEach((s) => allPoints.push({ lat: s.latitude, lon: s.longitude }));
  });
  buses.forEach((b) => {
    if (selectedRouteId && b.current_route_id !== Number(selectedRouteId)) return;
    if (b.current_lat && b.current_lon) {
      allPoints.push({ lat: b.current_lat, lon: b.current_lon });
    }
  });

  if (allPoints.length === 0) {
    svgEl.innerHTML = `<text x="50%" y="50%" text-anchor="middle" fill="#64748b">No route coordinates available</text>`;
    return;
  }

  let minLat = Math.min(...allPoints.map((p) => p.lat));
  let maxLat = Math.max(...allPoints.map((p) => p.lat));
  let minLon = Math.min(...allPoints.map((p) => p.lon));
  let maxLon = Math.max(...allPoints.map((p) => p.lon));

  const padLat = Math.max(0.02, (maxLat - minLat) * 0.16);
  const padLon = Math.max(0.02, (maxLon - minLon) * 0.16);
  minLat -= padLat;
  maxLat += padLat;
  minLon -= padLon;
  maxLon += padLon;

  const W = 760;
  const H = 360;
  const projX = (lon) => 40 + ((lon - minLon) / (maxLon - minLon || 1)) * (W - 80);
  const projY = (lat) => H - 35 - ((lat - minLat) / (maxLat - minLat || 1)) * (H - 70);

  let html = `<defs>
    <pattern id="grid" width="38" height="38" patternUnits="userSpaceOnUse">
      <path d="M 38 0 L 0 0 0 38" fill="none" stroke="#e2e8f0" stroke-width="0.7"/>
    </pattern>
  </defs>
  <rect width="100%" height="100%" fill="url(#grid)" />`;

  routes.forEach((r) => {
    if (selectedRouteId && r.id !== Number(selectedRouteId)) return;
    const stops = r.stops || [];
    if (stops.length >= 2) {
      const pts = stops.map((s) => `${projX(s.longitude).toFixed(1)},${projY(s.latitude).toFixed(1)}`).join(" ");
      html += `<polyline points="${pts}" fill="none" stroke="${r.color_hex || "#2563eb"}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" opacity="0.75" />`;
    }
    stops.forEach((s) => {
      const x = projX(s.longitude);
      const y = projY(s.latitude);
      html += `<circle cx="${x}" cy="${y}" r="5.5" fill="#ffffff" stroke="${r.color_hex || "#2563eb"}" stroke-width="2.5">
        <title>${r.route_code}: ${s.name} (Seq ${s.sequence_order})</title>
      </circle>`;
      if (selectedRouteId || s.sequence_order === 1 || s.sequence_order === stops.length) {
        html += `<text x="${x + 7}" y="${y - 6}" font-size="10.5" font-weight="600" fill="#1e293b">${s.name}</text>`;
      }
    });
  });

  buses.forEach((b) => {
    if (selectedRouteId && b.current_route_id !== Number(selectedRouteId)) return;
    if (b.current_lat == null || b.current_lon == null) return;
    const x = projX(b.current_lon);
    const y = projY(b.current_lat);
    const fill = !b.gps_valid ? "#64748b" : b.status === "delayed" ? "#dc2626" : "#059669";
    html += `<g transform="translate(${x}, ${y})">
      <circle r="11" fill="${fill}" opacity="0.22" />
      <rect x="-11" y="-8" width="22" height="16" rx="4" fill="${fill}" stroke="#ffffff" stroke-width="1.8" />
      <text x="0" y="3.5" text-anchor="middle" font-size="7.5" font-weight="800" fill="#ffffff">${b.bus_number.replace("ST-", "")}</text>
      <title>${b.bus_number} (${b.route_code || "-"}) | ${b.avg_speed_kmh} km/h | GPS ${b.gps_valid ? "Valid" : "FAULT"}</title>
    </g>`;
  });

  svgEl.setAttribute("viewBox", `0 0 ${W} ${H}`);
  svgEl.innerHTML = html;
}
