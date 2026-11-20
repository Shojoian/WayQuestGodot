<?php
/**
 * Teacher Class Schedule Portal
 * Upload to: https://wayquest.site/teacher/index.php
 */
?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>WayQuest — Teacher Schedule Portal</title>
  <style>
    :root {
      --bg: #0f172a;
      --card: #162033;
      --chip: #1e293b;
      --border: #334155;
      --text: #f1f5f9;
      --muted: #94a3b8;
      --primary: #15803d;
      --accent: #4ade80;
      --amber: #f0a02a;
      --danger: #dc2626;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
      background: radial-gradient(circle at top, #17253d 0%, var(--bg) 60%);
      color: var(--text);
      min-height: 100vh;
      padding: 24px 16px 64px;
    }
    .wrap { max-width: 920px; margin: 0 auto; display: grid; gap: 18px; }
    .header {
      display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 12px;
      padding: 18px 22px; background: var(--card); border: 1px solid var(--border); border-radius: 18px;
    }
    .header h1 { margin: 0; font-size: 22px; letter-spacing: 0.3px; }
    .header p { margin: 4px 0 0; color: var(--muted); font-size: 14px; }
    .card {
      background: var(--card); border: 1px solid var(--border); border-radius: 18px; padding: 20px;
      display: grid; gap: 14px;
    }
    .grid2 { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; }
    label { display: block; font-size: 13px; font-weight: 600; color: var(--muted); margin-bottom: 6px; }
    input, select {
      width: 100%; padding: 11px 13px; border-radius: 12px; border: 1px solid var(--border);
      background: var(--chip); color: var(--text); font-size: 15px; outline: none;
    }
    input:focus, select:focus { border-color: var(--accent); }
    .btn {
      border: 1px solid var(--border); background: var(--chip); color: var(--text);
      padding: 11px 16px; border-radius: 12px; font-size: 15px; font-weight: 600; cursor: pointer;
      display: inline-flex; align-items: center; justify-content: center; gap: 8px;
    }
    .btn:hover { border-color: #64748b; }
    .btn-primary { background: var(--primary); border-color: var(--accent); color: #fff; }
    .btn-danger { background: rgba(220,38,38,0.18); border-color: #f87171; color: #fecaca; }
    .days-row { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
    .day-chip {
      padding: 8px 12px; border-radius: 10px; border: 1px solid var(--border);
      background: var(--chip); color: var(--muted); font-size: 13px; font-weight: 600; cursor: pointer;
      user-select: none;
    }
    .day-chip.on { background: var(--primary); border-color: var(--accent); color: #fff; }
    .floor-wrap { display: grid; gap: 10px; margin-top: 6px; }
    .sub-bld-hdr { display: flex; justify-content: space-between; font-size: 13px; font-weight: 700; color: var(--text); }
    .sub-bld-hdr span:last-child { color: var(--muted); font-weight: 500; }
    .bld-frame {
      background: #0e1524; border: 2px solid #475569; border-top-width: 4px;
      border-radius: 12px 12px 6px 6px; overflow: hidden;
    }
    .fl-row {
      display: flex; align-items: center; gap: 8px; padding: 8px;
      border-bottom: 2px solid #334155;
    }
    .fl-row:last-child { border-bottom: none; }
    .fl-tag { width: 34px; text-align: center; font-weight: 700; font-size: 13px; color: var(--amber); flex-shrink: 0; }
    .fl-rooms { display: flex; gap: 6px; flex: 1; }
    .rm-btn {
      flex: 1; min-height: 40px; border-radius: 8px; border: 2px solid #3b4b63;
      background: var(--chip); color: var(--text); font-weight: 600; font-size: 13px; cursor: pointer;
      padding: 4px 6px;
    }
    .rm-btn.on { background: var(--primary); border-color: var(--accent); color: #fff; }
    .item-list { display: grid; gap: 10px; }
    .item-row {
      display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px;
      padding: 12px 14px; background: var(--chip); border: 1px solid var(--border); border-radius: 14px;
    }
    .code-banner {
      display: none; padding: 18px 20px; border-radius: 16px;
      background: rgba(21, 128, 61, 0.22); border: 2px solid var(--accent);
      align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 12px;
    }
    .code-big { font-size: 32px; font-weight: 800; letter-spacing: 4px; color: var(--accent); }
    .status { font-size: 14px; color: var(--accent); min-height: 20px; }
    .status.err { color: #f87171; }
  </style>
</head>
<body>
<div class="wrap">
  <div class="header">
    <div>
      <h1>WayQuest Teacher Schedule Portal</h1>
      <p>Create a class schedule and share the 6-character code with your students.</p>
    </div>
    <div style="display:flex; gap:8px; align-items:center;">
      <input id="loadCodeInput" placeholder="Existing code..." style="width:160px; text-transform:uppercase;" maxlength="12" />
      <button class="btn" id="btnLoadCode" type="button">Load Code</button>
    </div>
  </div>

  <div class="code-banner" id="codeBanner">
    <div>
      <div style="font-size:13px; color:var(--muted);">Share this code with students:</div>
      <div class="code-big" id="codeDisplay">------</div>
    </div>
    <button class="btn btn-primary" id="btnCopyCode" type="button">Copy Code</button>
  </div>

  <div class="card">
    <div class="grid2">
      <div>
        <label for="className">Class / Section Name *</label>
        <input id="className" placeholder="e.g. Grade 11 - STEM A" />
      </div>
      <div>
        <label for="adviserName">Adviser / Teacher (optional)</label>
        <input id="adviserName" placeholder="e.g. Ms. Santos" />
      </div>
      <div>
        <label for="editPin">Edit PIN (optional, protects updates)</label>
        <input id="editPin" type="password" placeholder="4+ digits or leave blank" />
      </div>
    </div>
  </div>

  <div class="card">
    <h2 style="margin:0; font-size:17px;">Add Class Period</h2>
    <div class="grid2">
      <div>
        <label for="sectionSelect">Building / Section *</label>
        <select id="sectionSelect"><option value="">Loading buildings...</option></select>
      </div>
      <div>
        <label for="subjectInput">Subject Name (optional)</label>
        <input id="subjectInput" placeholder="e.g. General Math, MAPEH" />
      </div>
      <div>
        <label for="timeInput">Start Time *</label>
        <input id="timeInput" type="time" value="08:00" />
      </div>
    </div>

    <div>
      <label>Tap Room on Building Layout</label>
      <div id="floorPreview" class="floor-wrap"></div>
      <div id="pickedRoomLabel" class="status" style="margin-top:8px;"></div>
    </div>

    <div>
      <label>Days *</label>
      <div class="days-row" id="daysRow">
        <button type="button" class="day-chip on" data-day="Mon">Mon</button>
        <button type="button" class="day-chip on" data-day="Tue">Tue</button>
        <button type="button" class="day-chip on" data-day="Wed">Wed</button>
        <button type="button" class="day-chip on" data-day="Thu">Thu</button>
        <button type="button" class="day-chip on" data-day="Fri">Fri</button>
        <button type="button" class="day-chip" data-day="Sat">Sat</button>
        <button type="button" class="day-chip" data-day="Sun">Sun</button>
        <button type="button" class="btn" id="btnWeekdays" style="padding:6px 10px; font-size:12px;">Weekdays</button>
        <button type="button" class="btn" id="btnDaily" style="padding:6px 10px; font-size:12px;">Daily</button>
      </div>
    </div>

    <div style="display:flex; justify-content:flex-end;">
      <button class="btn btn-primary" id="btnAddItem" type="button">+ Add to Class Schedule</button>
    </div>
  </div>

  <div class="card">
    <div style="display:flex; justify-content:space-between; align-items:center;">
      <h2 style="margin:0; font-size:17px;">Scheduled Periods (<span id="itemCount">0</span>)</h2>
      <button class="btn btn-primary" id="btnSavePack" type="button">Save &amp; Generate Code</button>
    </div>
    <div id="formStatus" class="status"></div>
    <div id="itemsList" class="item-list"></div>
  </div>
</div>

<script>
const REGISTRY_URL = "../backend/api_wayfinder.php?action=export&format=registry";
const SCHEDULE_API = "../backend/api_class_schedule.php";
const SUFFIXES = ["building","buildings","bldg","bldg.","classroom","classrooms","room","rooms","annex","wing"];

let sections = {};
let activeCode = "";
let picked = { building_app_id: "", building_name: "", room: "", floor: 0 };
let items = [];

function sectionKey(name) {
  const toks = (name || "").trim().split(/\s+/).filter(Boolean);
  while (toks.length > 1) {
    const last = toks[toks.length - 1].toLowerCase();
    if (/^\d+$/.test(last) || SUFFIXES.includes(last)) toks.pop();
    else break;
  }
  return toks.join(" ");
}

function minRoomNum(layout) {
  let best = 999999;
  if (!Array.isArray(layout)) return best;
  layout.forEach(fl => {
    if (!Array.isArray(fl)) return;
    fl.forEach(r => {
      const m = String(r || "").trim().match(/^(?:room\s+|rm\.?\s+)?(\d+)$/i);
      if (m) best = Math.min(best, parseInt(m[1], 10));
    });
  });
  return best;
}

function ordinal(n) {
  if (!n || n <= 0) return "";
  const m = n % 100;
  if (m >= 11 && m <= 13) return n + "th Floor";
  if (n % 10 === 1) return n + "st Floor";
  if (n % 10 === 2) return n + "nd Floor";
  if (n % 10 === 3) return n + "rd Floor";
  return n + "th Floor";
}

function fmtTime(h, m) {
  const suf = h >= 12 ? "PM" : "AM";
  const h12 = (h % 12) || 12;
  return `${h12}:${String(m).padStart(2, "0")} ${suf}`;
}

function effectiveLayout(b) {
  if (Array.isArray(b.layout) && b.layout.length) return b.layout;
  const fl = parseInt(b.floors || 0, 10);
  const rm = parseInt(b.rooms || 0, 10);
  if (fl > 0 && rm > 0) {
    const out = [];
    let n = 1;
    for (let f = 0; f < fl; f++) {
      const row = [];
      for (let r = 0; r < rm; r++) row.push(String(n++));
      out.push(row);
    }
    return out;
  }
  return [];
}

async function loadBuildings() {
  const sel = document.getElementById("sectionSelect");
  try {
    const res = await fetch(REGISTRY_URL);
    const data = await res.json();
    const list = (data.buildings || []).filter(b => b && b.is_active !== false && String(b.name || "").trim() !== "");
    sections = {};
    const seen = new Set();
    list.forEach(b => {
      const nm = String(b.name || "").trim();
      const dedupKey = nm.toLowerCase() + "|" + JSON.stringify(b.layout || []);
      if (seen.has(dedupKey)) return;
      seen.add(dedupKey);
      const k = sectionKey(nm);
      if (!sections[k]) sections[k] = [];
      sections[k].push(b);
    });
    Object.values(sections).forEach(arr => arr.sort((a, b) => {
      const ma = minRoomNum(effectiveLayout(a));
      const mb = minRoomNum(effectiveLayout(b));
      if (ma !== mb) return ma - mb;
      return String(a.name || "").localeCompare(String(b.name || ""));
    }));
    const keys = Object.keys(sections).sort((a, b) => a.localeCompare(b));
    sel.innerHTML = '<option value="">-- Select Building / Section --</option>' +
      keys.map(k => `<option value="${k.replace(/"/g, '&quot;')}">${k}</option>`).join("");
  } catch (e) {
    sel.innerHTML = '<option value="">Failed to load buildings</option>';
  }
}

function renderFloorGrid(secKey) {
  const wrap = document.getElementById("floorPreview");
  const lbl = document.getElementById("pickedRoomLabel");
  wrap.innerHTML = "";
  lbl.textContent = "";
  picked = { building_app_id: "", building_name: "", room: "", floor: 0 };
  const blds = sections[secKey] || [];
  if (!blds.length) return;
  picked.building_app_id = blds[0].app_id || "";
  picked.building_name = blds[0].name || "";

  let hasAnyGrid = false;
  blds.forEach(b => {
    const layout = effectiveLayout(b);
    if (!layout.length) return;
    hasAnyGrid = true;
    const box = document.createElement("div");
    if (blds.length > 1) {
      const hdr = document.createElement("div");
      hdr.className = "sub-bld-hdr";
      hdr.innerHTML = `<span>${b.name}</span><span></span>`;
      box.appendChild(hdr);
    }
    const frame = document.createElement("div");
    frame.className = "bld-frame";
    for (let fIdx = layout.length - 1; fIdx >= 0; fIdx--) {
      const floorNo = fIdx + 1;
      const row = document.createElement("div");
      row.className = "fl-row";
      row.innerHTML = `<div class="fl-tag">${floorNo}F</div>`;
      const rms = document.createElement("div");
      rms.className = "fl-rooms";
      const cells = layout[fIdx] || [];
      for (let i = 0; i < cells.length; i++) {
        const rm = String(cells[i] || "").trim();
        let span = 1;
        while (rm && i + 1 < cells.length && String(cells[i + 1] || "").trim() === rm) { span++; i++; }
        if (!rm) continue;
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "rm-btn";
        btn.style.flex = String(span);
        btn.textContent = rm;
        btn.onclick = () => {
          wrap.querySelectorAll(".rm-btn").forEach(x => x.classList.remove("on"));
          btn.classList.add("on");
          picked = {
            building_app_id: b.app_id || "",
            building_name: b.name || "",
            room: rm,
            floor: floorNo
          };
          const disp = /^\d+$/.test(rm) ? "Room " + rm : rm;
          lbl.textContent = `Selected: ${disp} • ${b.name} • ${ordinal(floorNo)}`;
        };
        rms.appendChild(btn);
      }
      row.appendChild(rms);
      frame.appendChild(row);
    }
    box.appendChild(frame);
    wrap.appendChild(box);
  });

  if (!hasAnyGrid) {
    lbl.textContent = `Selected: ${picked.building_name} (no floor grid in database)`;
  }
}

function renderItems() {
  items.sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
  document.getElementById("itemCount").textContent = items.length;
  const list = document.getElementById("itemsList");
  list.innerHTML = "";
  items.forEach((it, idx) => {
    const row = document.createElement("div");
    row.className = "item-row";
    const dispRm = it.room ? (/^\d+$/.test(it.room) ? "Room " + it.room : it.room) : "";
    const fl = it.floor > 0 ? " • " + ordinal(it.floor) : "";
    row.innerHTML = `
      <div>
        <div style="font-weight:700;">${fmtTime(it.hour, it.minute)} — ${it.building_name}${dispRm ? " (" + dispRm + fl + ")" : ""}</div>
        <div style="font-size:13px; color:var(--muted);">${it.days.join(", ")}${it.subject ? " • " + it.subject : ""}</div>
      </div>
      <button type="button" class="btn btn-danger" style="padding:7px 12px; font-size:13px;">Remove</button>
    `;
    row.querySelector("button").onclick = () => { items.splice(idx, 1); renderItems(); };
    list.appendChild(row);
  });
}

document.getElementById("sectionSelect").onchange = e => renderFloorGrid(e.target.value);
document.querySelectorAll(".day-chip").forEach(ch => ch.onclick = () => ch.classList.toggle("on"));
document.getElementById("btnWeekdays").onclick = () => {
  document.querySelectorAll(".day-chip").forEach(ch => ch.classList.toggle("on", !["Sat","Sun"].includes(ch.dataset.day)));
};
document.getElementById("btnDaily").onclick = () => {
  document.querySelectorAll(".day-chip").forEach(ch => ch.classList.add("on"));
};

document.getElementById("btnAddItem").onclick = () => {
  const st = document.getElementById("formStatus");
  st.className = "status";
  if (!picked.building_name) {
    st.className = "status err";
    st.textContent = "Please select a building first.";
    return;
  }
  const days = [...document.querySelectorAll(".day-chip.on")].map(x => x.dataset.day);
  if (!days.length) {
    st.className = "status err";
    st.textContent = "Pick at least one day.";
    return;
  }
  const [hh, mm] = (document.getElementById("timeInput").value || "08:00").split(":").map(Number);
  items.push({
    building_app_id: picked.building_app_id,
    building_name: picked.building_name,
    room: picked.room,
    floor: picked.floor,
    subject: document.getElementById("subjectInput").value.trim(),
    days,
    hour: hh,
    minute: mm
  });
  document.getElementById("subjectInput").value = "";
  st.textContent = "";
  renderItems();
};

document.getElementById("btnSavePack").onclick = async () => {
  const st = document.getElementById("formStatus");
  st.className = "status";
  st.textContent = "Saving...";
  try {
    const res = await fetch(SCHEDULE_API + "?action=save", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        code: activeCode,
        class_name: document.getElementById("className").value.trim(),
        adviser_name: document.getElementById("adviserName").value.trim(),
        edit_pin: document.getElementById("editPin").value.trim(),
        items
      })
    });
    const out = await res.json();
    if (!out.ok) {
      st.className = "status err";
      st.textContent = out.error || "Failed to save.";
      return;
    }
    activeCode = out.code;
    document.getElementById("codeDisplay").textContent = activeCode;
    document.getElementById("codeBanner").style.display = "flex";
    st.textContent = out.updated ? "Schedule updated!" : "Class code generated!";
  } catch (e) {
    st.className = "status err";
    st.textContent = "Network error saving schedule.";
  }
};

document.getElementById("btnLoadCode").onclick = async () => {
  const code = document.getElementById("loadCodeInput").value.trim().toUpperCase();
  const st = document.getElementById("formStatus");
  if (!code) return;
  st.className = "status";
  st.textContent = "Loading " + code + "...";
  try {
    const res = await fetch(SCHEDULE_API + "?action=fetch&code=" + encodeURIComponent(code));
    const out = await res.json();
    if (!out.ok) {
      st.className = "status err";
      st.textContent = out.error || "Code not found.";
      return;
    }
    activeCode = out.pack.code;
    document.getElementById("className").value = out.pack.class_name || "";
    document.getElementById("adviserName").value = out.pack.adviser_name || "";
    document.getElementById("codeDisplay").textContent = activeCode;
    document.getElementById("codeBanner").style.display = "flex";
    items = out.items || [];
    renderItems();
    st.textContent = "Loaded class schedule " + activeCode;
  } catch (e) {
    st.className = "status err";
    st.textContent = "Network error loading code.";
  }
};

document.getElementById("btnCopyCode").onclick = () => {
  if (activeCode && navigator.clipboard) {
    navigator.clipboard.writeText(activeCode);
    document.getElementById("btnCopyCode").textContent = "Copied!";
    setTimeout(() => document.getElementById("btnCopyCode").textContent = "Copy Code", 1500);
  }
};

loadBuildings();
</script>
</body>
</html>
