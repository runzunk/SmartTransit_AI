/* Admin Web Dashboard Logic */

document.querySelectorAll(".tab-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab-btn").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(btn.dataset.atab).classList.add("active");
  });
});

function checkAdminAccess() {
  const user = getStoredUser();
  const allowed = user && user.role === "admin";
  document.getElementById("adm-workspace").style.display = allowed ? "block" : "none";
  document.getElementById("adm-login-form").style.display = allowed ? "none" : "grid";
  document.getElementById("adm-logout-btn").style.display = user ? "inline-flex" : "none";
  if (allowed) {
    document.getElementById("adm-auth-msg").innerHTML =
      `Signed in as <strong>${user.full_name}</strong> (<span class="badge badge-warning">${user.role}</span>)`;
    loadAdminData();
  }
}

document.getElementById("adm-demo-btn").addEventListener("click", async () => {
  try {
    await demoLogin("admin1", "admin1234");
    checkAdminAccess();
  } catch (err) { alert(err.message); }
});

document.getElementById("adm-logout-btn").addEventListener("click", () => {
  clearAuth();
  checkAdminAccess();
});

document.getElementById("adm-login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await demoLogin(document.getElementById("adm-user").value, document.getElementById("adm-pass").value);
    checkAdminAccess();
  } catch (err) { alert("Sign in failed: " + err.message); }
});

function renderEvaluation(ev) {
  if (!ev) return;
  const ds = ev.dataset_summary;
  document.getElementById("eval-window-info").textContent =
    `${ds.split_strategy} | Total: ${ds.total_records} (Train: ${ds.train_records}, Val: ${ds.validation_records}, Test: ${ds.test_records})`;

  const maxMae = Math.max(...ev.comparison.map((m) => m.mae_sec), 1);
  document.getElementById("eval-comparison-body").innerHTML = ev.comparison.map((m) => {
    const pct = Math.min(100, Math.round((m.mae_sec / maxMae) * 100));
    const isBest = m.mae_sec === Math.min(...ev.comparison.map((x) => x.mae_sec));
    return `
      <tr>
        <td><strong>${m.method}</strong> ${isBest ? '<span class="badge badge-success">Best</span>' : ""}</td>
        <td><span class="badge ${m.kind === "ml_model" ? "badge-info" : "badge-neutral"}">${m.kind === "ml_model" ? "ML" : "Baseline"}</span></td>
        <td class="mono">${m.val_mae_sec}s</td>
        <td class="mono"><strong>${m.mae_sec}s</strong></td>
        <td class="mono">${m.rmse_sec}s</td>
        <td class="mono">${m.mape_pct}%</td>
        <td><div class="bar-track"><div class="bar-fill" style="width:${pct}%; background:${isBest ? "#059669" : "#2563eb"};"></div></div></td>
      </tr>
    `;
  }).join("");

  const st = ev.stress_tests;
  document.getElementById("eval-stress-body").innerHTML = `
    <div style="margin-bottom:0.65rem;">
      <div class="kpi-label">Clean Chronological Test</div>
      <div class="mono">MAE ${st.clean_test.mae_sec}s &bull; RMSE ${st.clean_test.rmse_sec}s &bull; MAPE ${st.clean_test.mape_pct}%</div>
    </div>
    <div style="margin-bottom:0.65rem;">
      <div class="kpi-label">25% Missing Speed/Delay Data</div>
      <div class="mono">MAE ${st.missing_data_25pct.mae_sec}s &bull; RMSE ${st.missing_data_25pct.rmse_sec}s &bull; MAPE ${st.missing_data_25pct.mape_pct}%</div>
    </div>
    <div>
      <div class="kpi-label">Delayed / Noisy GTFS-RT Feed</div>
      <div class="mono">MAE ${st.delayed_feed_noisy.mae_sec}s &bull; RMSE ${st.delayed_feed_noisy.rmse_sec}s &bull; MAPE ${st.delayed_feed_noisy.mape_pct}%</div>
    </div>
  `;

  document.getElementById("eval-route-body").innerHTML = ev.per_route_metrics.map((r) => `
    <tr>
      <td>${r.route_label}</td>
      <td class="mono">${r.test_samples}</td>
      <td class="mono">${r.mae_sec}s</td>
      <td class="mono">${r.rmse_sec}s</td>
    </tr>
  `).join("");

  const maxImp = Math.max(...ev.feature_importances.map((f) => f.importance), 0.01);
  document.getElementById("eval-feat-body").innerHTML = ev.feature_importances.slice(0, 7).map((f) => `
    <div style="margin-bottom:0.45rem;">
      <div style="display:flex; justify-content:space-between; font-size:0.8rem;">
        <span class="mono">${f.feature}</span>
        <strong>${(f.importance * 100).toFixed(1)}%</strong>
      </div>
      <div class="bar-track" style="height:7px;">
        <div class="bar-fill" style="width:${Math.round((f.importance / maxImp) * 100)}%;"></div>
      </div>
    </div>
  `).join("");
}

async function toggleUserActive(id, currentActive) {
  try {
    await apiFetch(`/api/admin/users/${id}`, {
      method: "PUT",
      body: JSON.stringify({ is_active: !currentActive }),
    });
    await loadAdminData();
  } catch (err) { alert(err.message); }
}

async function changeUserRole(id, roleName) {
  try {
    await apiFetch(`/api/admin/users/${id}`, {
      method: "PUT",
      body: JSON.stringify({ role_name: roleName }),
    });
    await loadAdminData();
  } catch (err) { alert(err.message); }
}

async function loadAdminData() {
  const user = getStoredUser();
  if (!user || user.role !== "admin") return;

  try {
    const [dash, users, roles] = await Promise.all([
      apiFetch("/api/admin/dashboard"),
      apiFetch("/api/admin/users"),
      apiFetch("/api/admin/roles"),
    ]);

    const k = dash.kpis;
    document.getElementById("adm-kpi-users").textContent = k.total_users;
    document.getElementById("adm-kpi-fleet").textContent = `${k.active_buses}/${k.total_buses} (${k.total_routes} routes)`;
    document.getElementById("adm-kpi-stops").textContent = `${k.total_stops} stops &bull; ${k.total_schedules} schedules`;
    document.getElementById("adm-kpi-gtfs").textContent = `${dash.gtfs_validation.valid_vehicles}/${dash.gtfs_validation.total_vehicles} Valid`;
    document.getElementById("adm-kpi-model").textContent = dash.config.active_ml_model;
    document.getElementById("adm-kpi-preds").textContent = `${k.total_predictions} logged (${k.fallback_predictions} fallback)`;

    renderEvaluation(dash.evaluation_summary);

    // Users table
    document.getElementById("adm-users-body").innerHTML = users.map((u) => `
      <tr>
        <td class="mono">${u.id}</td>
        <td><strong>${u.full_name}</strong><div class="muted mono">${u.username}</div></td>
        <td>${u.email}</td>
        <td>
          <select onchange="changeUserRole(${u.id}, this.value)" style="width:auto; padding:0.25rem;">
            <option value="passenger" ${u.role === "passenger" ? "selected" : ""}>passenger</option>
            <option value="operator" ${u.role === "operator" ? "selected" : ""}>operator</option>
            <option value="admin" ${u.role === "admin" ? "selected" : ""}>admin</option>
          </select>
        </td>
        <td><span class="badge ${u.is_active ? "badge-success" : "badge-danger"}">${u.is_active ? "Active" : "Disabled"}</span></td>
        <td><button class="btn btn-outline btn-sm" onclick="toggleUserActive(${u.id}, ${u.is_active})">${u.is_active ? "Disable" : "Enable"}</button></td>
      </tr>
    `).join("");

    // Roles list
    document.getElementById("adm-roles-list").innerHTML = roles.map((r) => `
      <div style="padding:0.55rem 0; border-bottom:1px solid #e2e8f0;">
        <div style="display:flex; justify-content:space-between;">
          <strong>${r.name.toUpperCase()}</strong>
          <span class="badge badge-neutral">${r.user_count} users</span>
        </div>
        <div class="muted">${r.description}</div>
        <div class="mono" style="margin-top:0.25rem; font-size:0.76rem; color:#1e3a8a;">${r.permissions.join(", ")}</div>
      </div>
    `).join("");

    // GTFS validation checks
    const gv = dash.gtfs_validation;
    const issuesHtml = gv.issues.length === 0
      ? `<div class="alert-banner info">All ${gv.total_vehicles} vehicles passed all 6 GTFS-Realtime validation checks.</div>`
      : gv.issues.map((iss) => `
          <div class="alert-banner danger">
            <strong>Bus ${iss.bus_number} (${iss.route_code || "-"})</strong>: ${iss.checks_failed.join("; ")}
          </div>
        `).join("");
    document.getElementById("adm-gtfs-checks").innerHTML = `
      ${issuesHtml}
      <div style="margin-top:0.5rem;">
        ${gv.validation_checks.map((c) => `<span class="badge badge-neutral" style="margin:0.15rem;">&#10003; ${c}</span>`).join("")}
      </div>
    `;

    // Activity logs
    document.getElementById("adm-activity-body").innerHTML = dash.recent_activity.map((a) => `
      <tr>
        <td class="mono">${formatTimeShort(a.created_at)}</td>
        <td><strong>${a.actor_username}</strong> <span class="muted">(${a.actor_role})</span></td>
        <td class="mono">${a.action}</td>
        <td>${a.resource} <div class="muted">${a.details}</div></td>
      </tr>
    `).join("");

    // Populate config form
    const c = dash.config;
    document.getElementById("cfg-model").value = c.active_ml_model;
    document.getElementById("cfg-conf").value = c.min_confidence_for_ai;
    document.getElementById("cfg-ontime").value = c.on_time_threshold_sec;
    document.getElementById("cfg-slight").value = c.slightly_delayed_threshold_sec;
    document.getElementById("cfg-fresh").value = c.gtfs_freshness_max_sec;
    document.getElementById("cfg-sim").value = String(c.simulation_enabled);
  } catch (err) {
    console.error(err);
  }
}

document.getElementById("rerun-eval-btn").addEventListener("click", async () => {
  const btn = document.getElementById("rerun-eval-btn");
  btn.disabled = true;
  btn.textContent = "Training & Evaluating...";
  try {
    const report = await apiFetch("/api/evaluation/run", { method: "POST" });
    renderEvaluation(report);
  } catch (err) {
    alert(err.message);
  } finally {
    btn.disabled = false;
    btn.textContent = "Re-run Chronological Evaluation";
  }
});

document.getElementById("adm-create-user-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/admin/users", {
      method: "POST",
      body: JSON.stringify({
        full_name: document.getElementById("au-name").value,
        username: document.getElementById("au-user").value,
        email: document.getElementById("au-email").value,
        password: document.getElementById("au-pass").value,
        role_name: document.getElementById("au-role").value,
      }),
    });
    e.target.reset();
    await loadAdminData();
  } catch (err) { alert(err.message); }
});

document.getElementById("adm-config-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  try {
    await apiFetch("/api/admin/config", {
      method: "PUT",
      body: JSON.stringify({
        active_ml_model: document.getElementById("cfg-model").value,
        min_confidence_for_ai: Number(document.getElementById("cfg-conf").value),
        on_time_threshold_sec: Number(document.getElementById("cfg-ontime").value),
        slightly_delayed_threshold_sec: Number(document.getElementById("cfg-slight").value),
        gtfs_freshness_max_sec: Number(document.getElementById("cfg-fresh").value),
        simulation_enabled: document.getElementById("cfg-sim").value === "true",
      }),
    });
    alert("Configuration saved.");
    await loadAdminData();
  } catch (err) { alert(err.message); }
});

checkAdminAccess();
