<?php
// teacher/schedules.php
require_once '../config.php';
require_once '../backend/auth.php';

requireRole('teacher', 'admin');
$default_teacher_name = trim((string)($_SESSION['user_full_name'] ?? ''));
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <link rel="icon" type="image/png" href="../../PICTURES/LOGO_BROWSER.png">
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Class Schedules &amp; Codes - WayQuest</title>
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.0/dist/css/bootstrap.min.css" rel="stylesheet">
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.10.5/font/bootstrap-icons.css">
    <link rel="stylesheet" href="../assets/css/style.css?v=7">
    <style>
      .bld-frame {
        background: #0f172a; border: 2px solid #334155; border-top-width: 4px;
        border-radius: 12px 12px 6px 6px; overflow: hidden;
      }
      .fl-row {
        display: flex; align-items: center; gap: 8px; padding: 8px;
        border-bottom: 2px solid #1e293b;
      }
      .fl-row:last-child { border-bottom: none; }
      .fl-tag { width: 34px; text-align: center; font-weight: 700; font-size: 13px; color: #f0a02a; flex-shrink: 0; }
      .fl-rooms { display: flex; gap: 6px; flex: 1; }
      .rm-btn {
        flex: 1; min-height: 40px; border-radius: 8px; border: 2px solid #334155;
        background: #1e293b; color: #f1f5f9; font-weight: 600; font-size: 13px; cursor: pointer;
        padding: 4px 6px; transition: all 0.12s ease;
      }
      .rm-btn:hover { border-color: #64748b; }
      .rm-btn.on { background: #15803d; border-color: #4ade80; color: #fff; }
      .rm-btn:disabled { opacity: 0.35; cursor: not-allowed; background: #0f172a; border-color: #1e293b; color: #64748b; }
      .day-chip {
        padding: 6px 12px; border-radius: 8px; border: 1px solid #cbd5e1;
        background: #f8fafc; color: #475569; font-size: 13px; font-weight: 600; cursor: pointer;
      }
      .day-chip.on { background: #15803d; border-color: #15803d; color: #fff; }
      .code-big { font-size: 28px; font-weight: 800; letter-spacing: 4px; color: #15803d; }
    </style>
</head>
<body class="bg-light">

    <?php include __DIR__ . '/_navbar.php'; ?>

    <div class="container mt-4 mb-5">
        <div class="d-flex flex-wrap justify-content-between align-items-center gap-3 mb-4">
            <div>
                <h2 class="mb-0 fw-bold"><i class="bi bi-calendar3 text-primary me-2"></i>Class Schedules &amp; Student Codes</h2>
                <p class="text-muted mb-0 small mt-1">Create a class schedule using campus building layouts and share the 6-character code with your students.</p>
            </div>
            <div class="d-flex gap-2 align-items-center">
                <input id="loadCodeInput" class="form-control form-control-sm text-uppercase" placeholder="Enter code to edit..." style="width:165px;" maxlength="12" />
                <button class="btn btn-sm btn-outline-primary" id="btnLoadCode" type="button">Load Code</button>
                <button class="btn btn-sm btn-outline-secondary" id="btnNewPack" type="button">New Class</button>
            </div>
        </div>

        <div class="alert alert-success d-none align-items-center justify-content-between flex-wrap gap-3 mb-4" id="codeBanner">
            <div>
                <div class="small text-muted">Share this code with your students (WayFinder App &rarr; My Schedule &rarr; Code):</div>
                <div class="code-big" id="codeDisplay">------</div>
            </div>
            <button class="btn btn-success" id="btnCopyCode" type="button"><i class="bi bi-clipboard me-1"></i> Copy Code</button>
        </div>

        <div class="card shadow-sm border-0 mb-4">
            <div class="card-body">
                <div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-2">
                    <div>
                        <h5 class="card-title fw-bold mb-0"><i class="bi bi-file-earmark-pdf text-danger me-2"></i>Import Class Program (PDF Template)</h5>
                        <div class="small text-muted">Upload a DepEd Class Program PDF to preview sections and generate student codes in one click.</div>
                    </div>
                </div>
                <div class="d-flex flex-wrap gap-2 align-items-center mt-2">
                    <input type="file" id="pdfFileInput" accept=".pdf" class="form-control" style="max-width:340px;" />
                    <button class="btn btn-outline-primary" id="btnParsePdf" type="button"><i class="bi bi-magic me-1"></i> Parse PDF</button>
                    <input type="password" id="pdfEditPin" class="form-control" placeholder="Optional Edit PIN" style="max-width:170px;" />
                    <button class="btn btn-success d-none" id="btnGenerateBatch" type="button"><i class="bi bi-lightning-charge me-1"></i> Generate Codes for Selected</button>
                </div>
                <div id="pdfStatus" class="small fw-semibold mt-2"></div>
                <div id="pdfPreviewWrap" class="mt-3 d-none">
                    <div class="d-flex justify-content-between align-items-center mb-2">
                        <span class="small fw-bold text-secondary">Detected Sections</span>
                        <button type="button" class="btn-close" id="btnClosePdfPreview" aria-label="Close preview" title="Close preview"></button>
                    </div>
                    <div class="table-responsive">
                        <table class="table table-sm table-hover align-middle mb-0">
                            <thead class="table-light">
                                <tr>
                                    <th style="width:36px;"><input type="checkbox" id="pdfCheckAll" checked /></th>
                                    <th>Class / Section</th>
                                    <th>Room &amp; Mapped Building</th>
                                    <th>Adviser</th>
                                    <th>Periods</th>
                                    <th>Code</th>
                                </tr>
                            </thead>
                            <tbody id="pdfPreviewBody"></tbody>
                        </table>
                    </div>
                </div>
            </div>
        </div>

        <div class="row g-4">
            <div class="col-lg-8">
                <div class="card shadow-sm border-0 mb-4">
                    <div class="card-body">
                        <h5 class="card-title fw-bold mb-3">1. Class Details</h5>
                        <div class="row g-3">
                            <div class="col-md-5">
                                <label class="form-label small fw-semibold" for="className">Class / Section Name *</label>
                                <input id="className" class="form-control" placeholder="e.g. Grade 11 - STEM A" />
                            </div>
                            <div class="col-md-4">
                                <label class="form-label small fw-semibold" for="adviserName">Adviser / Teacher</label>
                                <input id="adviserName" class="form-control" value="<?= htmlspecialchars($default_teacher_name) ?>" placeholder="e.g. Ms. Santos" />
                            </div>
                            <div class="col-md-3">
                                <label class="form-label small fw-semibold" for="editPin">Edit PIN (optional)</label>
                                <input id="editPin" type="password" class="form-control" placeholder="Protect edits" />
                            </div>
                        </div>
                    </div>
                </div>

                <div class="card shadow-sm border-0 mb-4">
                    <div class="card-body">
                        <h5 class="card-title fw-bold mb-3">2. Add Class Period</h5>
                        <div class="row g-3 mb-3">
                            <div class="col-md-5">
                                <label class="form-label small fw-semibold" for="sectionSelect">Building / Section *</label>
                                <select id="sectionSelect" class="form-select"><option value="">Loading buildings...</option></select>
                            </div>
                            <div class="col-md-4">
                                <label class="form-label small fw-semibold" for="subjectInput">Subject Name (optional)</label>
                                <input id="subjectInput" class="form-control" placeholder="e.g. General Math, MAPEH" />
                            </div>
                            <div class="col-md-3">
                                <label class="form-label small fw-semibold" for="timeInput">Start Time *</label>
                                <input id="timeInput" type="time" class="form-control" value="08:00" />
                            </div>
                        </div>

                        <div class="mb-3">
                            <label class="form-label small fw-semibold">Tap Room on Building Floor Layout</label>
                            <div id="floorPreview" class="d-grid gap-2"></div>
                            <div id="pickedRoomLabel" class="small fw-semibold text-success mt-2"></div>
                        </div>

                        <div class="mb-3">
                            <label class="form-label small fw-semibold">Days *</label>
                            <div class="d-flex flex-wrap gap-2 align-items-center" id="daysRow">
                                <button type="button" class="day-chip on" data-day="Mon">Mon</button>
                                <button type="button" class="day-chip on" data-day="Tue">Tue</button>
                                <button type="button" class="day-chip on" data-day="Wed">Wed</button>
                                <button type="button" class="day-chip on" data-day="Thu">Thu</button>
                                <button type="button" class="day-chip on" data-day="Fri">Fri</button>
                                <button type="button" class="day-chip" data-day="Sat">Sat</button>
                                <button type="button" class="day-chip" data-day="Sun">Sun</button>
                                <button type="button" class="btn btn-sm btn-outline-secondary ms-2" id="btnWeekdays">Weekdays</button>
                                <button type="button" class="btn btn-sm btn-outline-secondary" id="btnDaily">Daily</button>
                            </div>
                        </div>

                        <div class="text-end">
                            <button class="btn btn-primary" id="btnAddItem" type="button"><i class="bi bi-plus-lg me-1"></i> Add to Class Schedule</button>
                        </div>
                    </div>
                </div>

                <div class="card shadow-sm border-0">
                    <div class="card-body">
                        <div class="d-flex justify-content-between align-items-center mb-3">
                            <h5 class="card-title fw-bold mb-0">3. Scheduled Periods (<span id="itemCount">0</span>)</h5>
                            <button class="btn btn-success" id="btnSavePack" type="button"><i class="bi bi-check2-circle me-1"></i> Save &amp; Generate Code</button>
                        </div>
                        <div id="formStatus" class="small fw-semibold mb-2"></div>
                        <div id="itemsList" class="d-grid gap-2"></div>
                    </div>
                </div>
            </div>

            <div class="col-lg-4">
                <div class="card shadow-sm border-0">
                    <div class="card-body">
                        <div class="d-flex justify-content-between align-items-center mb-3">
                            <h5 class="card-title fw-bold mb-0">Existing Class Codes</h5>
                            <button class="btn btn-sm btn-outline-secondary" id="btnRefreshPacks" type="button"><i class="bi bi-arrow-clockwise"></i></button>
                        </div>
                        <div id="packsList" class="d-grid gap-2 small text-muted">Loading...</div>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <!-- Remove Confirmation Modal -->
    <div class="modal fade" id="confirmRemoveModal" tabindex="-1" aria-hidden="true">
      <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">
          <div class="modal-header">
            <h5 class="modal-title fw-bold text-danger"><i class="bi bi-exclamation-triangle me-2"></i>Remove Schedule?</h5>
            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
          </div>
          <div class="modal-body" id="confirmRemoveBody">
            Are you sure you want to remove this schedule period?
          </div>
          <div class="modal-footer">
            <button type="button" class="btn btn-outline-secondary" data-bs-dismiss="modal">Cancel</button>
            <button type="button" class="btn btn-danger" id="btnConfirmRemove">Remove</button>
          </div>
        </div>
      </div>
    </div>

    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.0/dist/js/bootstrap.bundle.min.js"></script>
    <script src="https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.min.js"></script>
    <script>
    if (window.pdfjsLib) {
      pdfjsLib.GlobalWorkerOptions.workerSrc = "https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.worker.min.js";
    }
    const REGISTRY_URL = "../backend/api_wayfinder.php?action=export&format=registry";
    const SCHEDULE_API = "../backend/api_class_schedule.php";
    const SUFFIXES = ["building","buildings","bldg","bldg.","classroom","classrooms","room","rooms","annex","wing"];

    let allBuildings = [];
    let sections = {};
    let activeCode = "";
    let picked = { building_app_id: "", building_name: "", room: "", floor: 0 };
    let items = [];
    let pendingRemoveIdx = -1;
    let removeModal = null;

    function sectionKey(name) {
      const toks = (name || "").trim().split(/\s+/).filter(Boolean);
      while (toks.length > 1) {
        const last = toks[toks.length - 1].toLowerCase();
        if (/^\d+$/.test(last) || SUFFIXES.includes(last)) toks.pop();
        else break;
      }
      return toks.join(" ");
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

    function isClassroomLabel(rm) {
      const s = String(rm || "").trim().toLowerCase();
      if (!s) return false;
      return !/\b(office|canteen|department|dept|library|field|court|forest|hall)\b/.test(s);
    }

    function isClassroomBuilding(b) {
      if (!b || b.is_active === false) return false;
      const cat = String(b.category || "").trim().toLowerCase();
      if (cat === "office" || cat === "landmark") return false;
      const nm = String(b.name || "").trim();
      if (!nm || /\b(office|canteen|field|court|forest|hall)\b/i.test(nm)) return false;
      const layout = effectiveLayout(b);
      if (!layout.length) return false;
      return layout.some(fl => Array.isArray(fl) && fl.some(rm => isClassroomLabel(rm)));
    }

    async function loadBuildings() {
      const sel = document.getElementById("sectionSelect");
      try {
        const res = await fetch(REGISTRY_URL);
        const data = await res.json();
        const list = (data.buildings || []).filter(isClassroomBuilding);
        allBuildings = list;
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

      let hasAnyGrid = false;
      blds.forEach(b => {
        const layout = effectiveLayout(b);
        if (!layout.length) return;
        hasAnyGrid = true;
        const box = document.createElement("div");
        if (blds.length > 1) {
          const hdr = document.createElement("div");
          hdr.className = "small fw-bold text-secondary mb-1";
          hdr.textContent = b.name;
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
            if (!isClassroomLabel(rm)) {
              btn.disabled = true;
              btn.title = "Not a classroom";
            } else {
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
            }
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
      if (!items.length) {
        list.innerHTML = '<div class="text-muted small">No periods added yet. Select a building and room above, then click "+ Add to Class Schedule".</div>';
        return;
      }
      items.forEach((it, idx) => {
        const row = document.createElement("div");
        row.className = "d-flex flex-wrap align-items-center justify-content-between gap-2 p-2 px-3 border rounded bg-white";
        const dispRm = it.room ? (/^\d+$/.test(it.room) ? "Room " + it.room : it.room) : "";
        const fl = it.floor > 0 ? " • " + ordinal(it.floor) : "";
        row.innerHTML = `
          <div>
            <div class="fw-bold">${fmtTime(it.hour, it.minute)} — ${it.building_name}${dispRm ? " (" + dispRm + fl + ")" : ""}</div>
            <div class="small text-muted">${it.days.join(", ")}${it.subject ? " • " + it.subject : ""}</div>
          </div>
          <button type="button" class="btn btn-sm btn-outline-danger">Remove</button>
        `;
        row.querySelector("button").onclick = () => {
          pendingRemoveIdx = idx;
          const label = it.subject ? `${it.subject} (${fmtTime(it.hour, it.minute)})` : `${it.building_name}${dispRm ? " - " + dispRm : ""} at ${fmtTime(it.hour, it.minute)}`;
          document.getElementById("confirmRemoveBody").textContent = `Are you sure you want to remove "${label}" from this class schedule?`;
          if (!removeModal) removeModal = new bootstrap.Modal(document.getElementById("confirmRemoveModal"));
          removeModal.show();
        };
        list.appendChild(row);
      });
    }

    async function loadExistingPacks() {
      const box = document.getElementById("packsList");
      try {
        const res = await fetch(SCHEDULE_API + "?action=list");
        const out = await res.json();
        if (!out.ok || !out.packs || !out.packs.length) {
          box.innerHTML = '<div class="text-muted small">No class codes created yet.</div>';
          return;
        }
        box.innerHTML = "";
        out.packs.forEach(p => {
          const b = document.createElement("button");
          b.type = "button";
          b.className = "btn btn-outline-secondary text-start d-flex justify-content-between align-items-center";
          b.innerHTML = `<div><div class="fw-bold text-dark">${p.class_name}</div><div class="small text-muted">${p.item_count} periods</div></div><span class="badge bg-success">${p.class_code}</span>`;
          b.onclick = () => loadPackByCode(p.class_code);
          box.appendChild(b);
        });
      } catch (e) {
        box.innerHTML = '<div class="text-danger small">Could not load codes.</div>';
      }
    }

    async function loadPackByCode(code) {
      const st = document.getElementById("formStatus");
      st.className = "small fw-semibold text-muted mb-2";
      st.textContent = "Loading " + code + "...";
      try {
        const res = await fetch(SCHEDULE_API + "?action=fetch&code=" + encodeURIComponent(code));
        const out = await res.json();
        if (!out.ok) {
          st.className = "small fw-semibold text-danger mb-2";
          st.textContent = out.error || "Code not found.";
          return;
        }
        activeCode = out.pack.code;
        document.getElementById("className").value = out.pack.class_name || "";
        document.getElementById("adviserName").value = out.pack.adviser_name || "";
        document.getElementById("codeDisplay").textContent = activeCode;
        const banner = document.getElementById("codeBanner");
        banner.classList.remove("d-none");
        banner.classList.add("d-flex");
        items = out.items || [];
        renderItems();
        st.className = "small fw-semibold text-success mb-2";
        st.textContent = "Loaded class schedule " + activeCode;
      } catch (e) {
        st.className = "small fw-semibold text-danger mb-2";
        st.textContent = "Network error loading code.";
      }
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
      if (!picked.building_name || !picked.room) {
        st.className = "small fw-semibold text-danger mb-2";
        st.textContent = "Please select a building and tap a classroom on the layout.";
        return;
      }
      const days = [...document.querySelectorAll(".day-chip.on")].map(x => x.dataset.day);
      if (!days.length) {
        st.className = "small fw-semibold text-danger mb-2";
        st.textContent = "Pick at least one day.";
        return;
      }
      const [hh, mm] = (document.getElementById("timeInput").value || "08:00").split(":").map(Number);
      const conflict = items.find(it => it.hour === hh && it.minute === mm && it.days.some(d => days.includes(d)));
      if (conflict) {
        const overlap = days.filter(d => conflict.days.includes(d)).join(", ");
        const cName = conflict.subject || conflict.building_name;
        st.className = "small fw-semibold text-danger mb-2";
        st.textContent = `Time conflict with "${cName}" at ${fmtTime(hh, mm)} (${overlap}).`;
        return;
      }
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
      st.className = "small fw-semibold text-muted mb-2";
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
          st.className = "small fw-semibold text-danger mb-2";
          st.textContent = out.error || "Failed to save.";
          return;
        }
        activeCode = out.code;
        document.getElementById("codeDisplay").textContent = activeCode;
        const banner = document.getElementById("codeBanner");
        banner.classList.remove("d-none");
        banner.classList.add("d-flex");
        st.className = "small fw-semibold text-success mb-2";
        st.textContent = out.updated ? "Schedule updated!" : "Class code generated!";
        loadExistingPacks();
      } catch (e) {
        st.className = "small fw-semibold text-danger mb-2";
        st.textContent = "Network error saving schedule.";
      }
    };

    document.getElementById("btnLoadCode").onclick = () => {
      const code = document.getElementById("loadCodeInput").value.trim().toUpperCase();
      if (code) loadPackByCode(code);
    };

    document.getElementById("btnNewPack").onclick = () => {
      activeCode = "";
      items = [];
      document.getElementById("className").value = "";
      document.getElementById("editPin").value = "";
      document.getElementById("codeBanner").classList.add("d-none");
      document.getElementById("codeBanner").classList.remove("d-flex");
      document.getElementById("formStatus").textContent = "";
      renderItems();
    };

    document.getElementById("btnCopyCode").onclick = () => {
      if (activeCode && navigator.clipboard) {
        navigator.clipboard.writeText(activeCode);
        document.getElementById("btnCopyCode").innerHTML = '<i class="bi bi-check2 me-1"></i> Copied!';
        setTimeout(() => document.getElementById("btnCopyCode").innerHTML = '<i class="bi bi-clipboard me-1"></i> Copy Code', 1500);
      }
    };

    document.getElementById("btnRefreshPacks").onclick = loadExistingPacks;
    document.getElementById("btnConfirmRemove").onclick = () => {
      if (pendingRemoveIdx >= 0 && pendingRemoveIdx < items.length) {
        items.splice(pendingRemoveIdx, 1);
        renderItems();
      }
      pendingRemoveIdx = -1;
      if (removeModal) removeModal.hide();
    };

    // ── DepEd Class Program PDF Importer ─────────────────────────────────────
    const ROOM_PREFIX_MAP = {
      SPB: "Special Program",
      APF: "APF",
      ENG: "English",
      MAPEH: "MAPEH",
      VE: "Values Education",
      MATH: "Math",
      MB: "Math",
      SCI: "Science",
      TLE: "TLE",
      STEM: "STEM",
      ABM: "ABM",
      HUMSS: "HUMSS Pagcor",
      TVL: "TVL",
      AVR: "AVR"
    };

    let parsedPacks = [];

    function expandDaysToken(tok) {
      let s = String(tok || "").replace(/[\[\]\s,]/g, "");
      const out = [];
      while (s.length) {
        if (/^Th/i.test(s)) { out.push("Thu"); s = s.slice(2); }
        else if (/^Sat/i.test(s)) { out.push("Sat"); s = s.slice(3); }
        else if (/^Sun/i.test(s)) { out.push("Sun"); s = s.slice(3); }
        else {
          const ch = s[0].toUpperCase();
          if (ch === "M") out.push("Mon");
          else if (ch === "T") out.push("Tue");
          else if (ch === "W") out.push("Wed");
          else if (ch === "F") out.push("Fri");
          s = s.slice(1);
        }
      }
      return [...new Set(out)];
    }

    function isDayOnlyLine(line) {
      return /^\[?\s*(?:M|T|W|Th|F|Sat|Sun)(?:[\s,]*(?:M|T|W|Th|F|Sat|Sun)){0,6}\s*\]?$/i.test(line.trim());
    }

    function isTeacherCodeLine(line) {
      return /^[A-Z]{2,5}[A-Z][A-Za-z\u00C0-\u024F]{2,}$/.test(line.trim());
    }

    function mapRoomCodeToBuilding(roomCode) {
      const raw = String(roomCode || "").trim();
      if (!raw) return { building_app_id: "", building_name: "", room: "", floor: 0 };
      const m = raw.match(/^([A-Za-z]+)\s*0*(\d+)$/);
      let prefix = raw.toUpperCase();
      let rmNum = "";
      if (m) {
        prefix = m[1].toUpperCase();
        rmNum = String(parseInt(m[2], 10));
      }
      const secHint = (ROOM_PREFIX_MAP[prefix] || prefix).toLowerCase();
      let candidates = allBuildings.filter(b => sectionKey(b.name).toLowerCase().includes(secHint));
      if (!candidates.length) {
        candidates = allBuildings.filter(b => String(b.name || "").toLowerCase().includes(secHint));
      }
      for (const b of candidates) {
        const lay = effectiveLayout(b);
        for (let fIdx = 0; fIdx < lay.length; fIdx++) {
          for (const cell of (lay[fIdx] || [])) {
            const cStr = String(cell || "").trim();
            if (rmNum && cStr.replace(/^0+/, "") === rmNum) {
              return { building_app_id: b.app_id || "", building_name: b.name, room: cStr, floor: fIdx + 1 };
            }
          }
        }
      }
      if (candidates.length) {
        return { building_app_id: candidates[0].app_id || "", building_name: candidates[0].name, room: rmNum || raw, floor: 0 };
      }
      return { building_app_id: "", building_name: raw, room: rmNum || raw, floor: 0 };
    }

    function parseTimeRangeStart(str) {
      const m = String(str || "").match(/(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})/);
      if (!m) return null;
      let hh = parseInt(m[1], 10);
      const mm = parseInt(m[2], 10);
      if (hh >= 1 && hh <= 6) hh += 12;
      return { hour: hh, minute: mm };
    }

    function parseCellEntries(cellItems, timeObj, mappedLoc) {
      const lines = [];
      // Viewport coordinates: smaller y is higher on the page
      const sorted = [...cellItems].sort((a, b) => (a.y - b.y) || (a.x - b.x));
      for (const it of sorted) {
        if (!lines.length || Math.abs(lines[lines.length - 1].y - it.y) > 4) {
          lines.push({ y: it.y, text: it.str });
        } else {
          lines[lines.length - 1].text += " " + it.str;
        }
      }
      const cleanLines = lines.map(l => l.text.replace(/\s+/g, " ").trim()).filter(Boolean);
      const out = [];
      let buf = [];
      for (let i = 0; i < cleanLines.length; i++) {
        const line = cleanLines[i];
        const brk = line.match(/^(.*?)\s*\[\s*([MTWThF\s,]+?)\s*\]\s*(.*)$/i);
        if (brk) {
          const subj = (buf.join(" ") + " " + brk[1]).replace(/\s+/g, " ").trim();
          const days = expandDaysToken(brk[2]);
          if (subj && days.length) {
            out.push({
              building_app_id: mappedLoc.building_app_id,
              building_name: mappedLoc.building_name,
              room: mappedLoc.room,
              floor: mappedLoc.floor,
              subject: subj,
              days,
              hour: timeObj.hour,
              minute: timeObj.minute
            });
          }
          buf = [];
          if (brk[3] && !isTeacherCodeLine(brk[3])) buf.push(brk[3]);
          else if (i + 1 < cleanLines.length && isTeacherCodeLine(cleanLines[i + 1])) i++;
          continue;
        }
        if (isDayOnlyLine(line) && buf.length) {
          const days = expandDaysToken(line);
          const subj = buf.join(" ").replace(/\s+/g, " ").trim();
          if (subj && days.length) {
            out.push({
              building_app_id: mappedLoc.building_app_id,
              building_name: mappedLoc.building_name,
              room: mappedLoc.room,
              floor: mappedLoc.floor,
              subject: subj,
              days,
              hour: timeObj.hour,
              minute: timeObj.minute
            });
          }
          buf = [];
          if (i + 1 < cleanLines.length && isTeacherCodeLine(cleanLines[i + 1])) i++;
          continue;
        }
        if (isTeacherCodeLine(line)) continue;
        buf.push(line);
      }
      return out;
    }

    async function extractHorizontalLines(page, viewport) {
      const ops = await page.getOperatorList();
      const OPS = pdfjsLib.OPS;
      const Util = pdfjsLib.Util;
      const stack = [];
      let ctm = [1, 0, 0, 1, 0, 0];
      const ys = [];

      const pushY = (px, py) => {
        const pt = Util.applyTransform([px, py], Util.transform(viewport.transform, ctm));
        ys.push(pt[1]);
      };

      for (let i = 0; i < ops.fnArray.length; i++) {
        const fn = ops.fnArray[i];
        const args = ops.argsArray[i];
        if (fn === OPS.save) {
          stack.push([...ctm]);
        } else if (fn === OPS.restore) {
          if (stack.length) ctm = stack.pop();
        } else if (fn === OPS.transform) {
          ctm = Util.transform(ctm, args);
        } else if (fn === OPS.rectangle) {
          const [rx, ry, rw, rh] = args;
          if (Math.abs(rw) > 120 && Math.abs(rh) <= 3) {
            pushY(rx, ry);
          } else if (Math.abs(rw) > 120 && Math.abs(rh) > 8) {
            pushY(rx, ry);
            pushY(rx, ry + rh);
          }
        } else if (fn === OPS.constructPath && Array.isArray(args[0]) && Array.isArray(args[1])) {
          const subFns = args[0];
          const coords = args[1];
          let ci = 0, curX = 0, curY = 0;
          for (const sfn of subFns) {
            if (sfn === OPS.moveTo) {
              curX = coords[ci++]; curY = coords[ci++];
            } else if (sfn === OPS.lineTo) {
              const nx = coords[ci++], ny = coords[ci++];
              if (Math.abs(ny - curY) < 1.5 && Math.abs(nx - curX) > 120) pushY(curX, curY);
              curX = nx; curY = ny;
            } else if (sfn === OPS.curveTo) {
              ci += 6;
            } else if (sfn === OPS.curveTo2 || sfn === OPS.curveTo3) {
              ci += 4;
            } else if (sfn === OPS.rectangle) {
              const rx = coords[ci++], ry = coords[ci++], rw = coords[ci++], rh = coords[ci++];
              if (Math.abs(rw) > 120 && Math.abs(rh) <= 3) pushY(rx, ry);
              else if (Math.abs(rw) > 120 && Math.abs(rh) > 8) { pushY(rx, ry); pushY(rx, ry + rh); }
            }
          }
        }
      }

      ys.sort((a, b) => a - b);
      const dedup = [];
      for (const y of ys) {
        if (!dedup.length || Math.abs(dedup[dedup.length - 1] - y) > 3) dedup.push(y);
      }
      return dedup;
    }

    function mergeHorizontalSpans(items) {
      const sorted = [...items].sort((a, b) => (a.y - b.y) || (a.x - b.x));
      const out = [];
      for (const it of sorted) {
        const prev = out[out.length - 1];
        if (prev && Math.abs(prev.y - it.y) <= 4 && (it.x - (prev.x + prev.w)) < 14 && (it.x - (prev.x + prev.w)) > -6) {
          prev.str = (prev.str + " " + it.str).replace(/\s+/g, " ").trim();
          prev.w = Math.max(prev.w, (it.x + it.w) - prev.x);
        } else {
          out.push({ ...it });
        }
      }
      return out;
    }

    async function parseClassProgramPdf(file) {
      const buf = await file.arrayBuffer();
      const pdf = await pdfjsLib.getDocument({ data: buf }).promise;
      let gradePrefix = "";
      let activeCols = [];
      let totalTextItems = 0;
      const packsByKey = new Map();

      for (let pNo = 1; pNo <= pdf.numPages; pNo++) {
        const page = await pdf.getPage(pNo);
        const viewport = page.getViewport({ scale: 1.0 });
        const tc = await page.getTextContent();
        const rawPts = tc.items
          .map(it => {
            const tx = pdfjsLib.Util.transform(viewport.transform, it.transform);
            return { str: String(it.str || "").trim(), x: tx[4], y: tx[5], w: Math.abs(it.width || 0) };
          })
          .filter(it => it.str !== "");
        totalTextItems += rawPts.length;
        const raw = mergeHorizontalSpans(rawPts);

        if (!gradePrefix) {
          const joined = raw.map(r => r.str).join(" ");
          const gm = joined.match(/GRADE\s+(\d{1,2})/i);
          if (gm) gradePrefix = "Grade " + gm[1] + " - ";
        }

        const roomHdr = raw.find(r => /^ROOM\s*NO\.?$/i.test(r.str) || /^ROOM\s*#?$/i.test(r.str));
        if (roomHdr) {
          const roomItems = raw
            .filter(r => r.x > roomHdr.x + 25 && Math.abs(r.y - roomHdr.y) < 10)
            .sort((a, b) => a.x - b.x);
          const secItems = raw.filter(r => r.x > roomHdr.x + 25 && r.y < roomHdr.y - 4 && r.y > roomHdr.y - 36);
          if (roomItems.length) {
            activeCols = roomItems.map((rm, idx) => {
              const left = idx === 0 ? (roomHdr.x + rm.x) * 0.5 : (roomItems[idx - 1].x + rm.x) * 0.5;
              const right = idx === roomItems.length - 1 ? 99999 : (rm.x + roomItems[idx + 1].x) * 0.5;
              const secName = secItems
                .filter(s => s.x >= left && s.x < right)
                .sort((a, b) => (a.y - b.y) || (a.x - b.x))
                .map(s => s.str).join(" ").replace(/\s+/g, " ").trim();
              const key = (secName || rm.str) + "|" + rm.str;
              if (!packsByKey.has(key)) {
                packsByKey.set(key, {
                  class_name: gradePrefix + (secName || rm.str),
                  room_code: rm.str,
                  mapped: mapRoomCodeToBuilding(rm.str),
                  adviser_name: "",
                  items: [],
                  code: ""
                });
              }
              return { key, left, right, center: rm.x };
            });
          }
        }

        if (!activeCols.length) continue;
        const firstLeft = activeCols[0].left;
        const leftCol = raw.filter(r => r.x < firstLeft).sort((a, b) => a.y - b.y);
        const mergedLeft = [];
        for (const it of leftCol) {
          if (mergedLeft.length && Math.abs(mergedLeft[mergedLeft.length - 1].y - it.y) < 16 && /-$/.test(mergedLeft[mergedLeft.length - 1].str)) {
            mergedLeft[mergedLeft.length - 1].str += it.str;
            mergedLeft[mergedLeft.length - 1].yMid = (mergedLeft[mergedLeft.length - 1].y + it.y) * 0.5;
          } else {
            mergedLeft.push({ ...it, yMid: it.y });
          }
        }

        const timeBands = [];
        for (const l of mergedLeft) {
          const t = parseTimeRangeStart(l.str);
          if (t) timeBands.push({ ...t, y: l.yMid, label: l.str });
        }
        const breakYs = raw.filter(r => /(HEALTH|LUNCH)\s+BREAK/i.test(r.str)).map(r => r.y);
        const adviserHdr = raw.find(r => /^ADVISER$/i.test(r.str));

        const topLimit = roomHdr ? roomHdr.y + 8 : 0;
        const bottomLimit = adviserHdr ? adviserHdr.y - 16 : viewport.height - 40;
        const hLines = await extractHorizontalLines(page, viewport);

        for (let bIdx = 0; bIdx < timeBands.length; bIdx++) {
          const tb = timeBands[bIdx];
          if (breakYs.some(by => Math.abs(by - tb.y) < 14)) continue;

          const lineAbove = [...hLines].reverse().find(ly => ly < tb.y - 2 && ly >= topLimit - 12);
          const lineBelow = hLines.find(ly => ly > tb.y + 2 && ly <= bottomLimit + 12);

          let bandTop = lineAbove !== undefined ? lineAbove : (bIdx === 0 ? topLimit : (timeBands[bIdx - 1].y + tb.y) * 0.5);
          if (lineAbove === undefined && bIdx > 0 && breakYs.some(by => Math.abs(by - timeBands[bIdx - 1].y) < 14)) {
            bandTop = timeBands[bIdx - 1].y + 8;
          }
          let bandBot = lineBelow !== undefined ? lineBelow : (bIdx === timeBands.length - 1 ? bottomLimit : (tb.y + timeBands[bIdx + 1].y) * 0.5);
          if (lineBelow === undefined && bIdx < timeBands.length - 1 && breakYs.some(by => Math.abs(by - timeBands[bIdx + 1].y) < 14)) {
            bandBot = timeBands[bIdx + 1].y - 8;
          }
          for (const col of activeCols) {
            const pack = packsByKey.get(col.key);
            const cellItems = raw.filter(r => r.x >= col.left && r.x < col.right && r.y >= bandTop - 1 && r.y < bandBot + 1);
            const parsed = parseCellEntries(cellItems, tb, pack.mapped);
            for (const p of parsed) {
              const dup = pack.items.some(ex => ex.hour === p.hour && ex.minute === p.minute && ex.days.some(d => p.days.includes(d)));
              if (!dup) pack.items.push(p);
            }
          }
        }

        if (adviserHdr) {
          for (const col of activeCols) {
            const pack = packsByKey.get(col.key);
            const adv = raw
              .filter(r => r.x >= col.left && r.x < col.right && Math.abs(r.y - adviserHdr.y) < 26)
              .sort((a, b) => (a.y - b.y) || (a.x - b.x))
              .map(r => r.str).join(" ").replace(/\s+/g, " ").trim();
            if (adv) pack.adviser_name = adv;
          }
        }
      }
      if (totalTextItems === 0) {
        throw new Error("This PDF has no selectable text (it may be a scanned image). Please export as a text PDF.");
      }
      return [...packsByKey.values()].filter(p => p.items.length > 0 && p.mapped && p.mapped.building_app_id);
    }

    function renderPdfPreview() {
      const wrap = document.getElementById("pdfPreviewWrap");
      const body = document.getElementById("pdfPreviewBody");
      const btnGen = document.getElementById("btnGenerateBatch");
      body.innerHTML = "";
      if (!parsedPacks.length) {
        wrap.classList.add("d-none");
        btnGen.classList.add("d-none");
        return;
      }
      wrap.classList.remove("d-none");
      btnGen.classList.remove("d-none");
      parsedPacks.forEach((p, idx) => {
        const tr = document.createElement("tr");
        const loc = p.mapped.building_app_id
          ? `${p.mapped.building_name} (Room ${p.mapped.room}${p.mapped.floor ? ", " + ordinal(p.mapped.floor) : ""})`
          : `${p.room_code} (unmapped)`;
        tr.innerHTML = `
          <td><input type="checkbox" class="pdf-row-chk" data-idx="${idx}" checked /></td>
          <td class="fw-bold">${p.class_name}</td>
          <td><span class="badge ${p.mapped.building_app_id ? "bg-light text-dark border" : "bg-warning text-dark"}">${loc}</span></td>
          <td>${p.adviser_name || "-"}</td>
          <td>${p.items.length}</td>
          <td id="pdfCodeCell_${idx}">${p.code ? `<span class="badge bg-success">${p.code}</span>` : "-"}</td>
        `;
        body.appendChild(tr);
      });
    }

    document.getElementById("pdfCheckAll").onchange = e => {
      document.querySelectorAll(".pdf-row-chk").forEach(c => c.checked = e.target.checked);
    };

    document.getElementById("btnClosePdfPreview").onclick = () => {
      document.getElementById("pdfPreviewWrap").classList.add("d-none");
      document.getElementById("btnGenerateBatch").classList.add("d-none");
      document.getElementById("pdfStatus").textContent = "";
    };

    document.getElementById("btnParsePdf").onclick = async () => {
      const st = document.getElementById("pdfStatus");
      const file = document.getElementById("pdfFileInput").files[0];
      if (!file) {
        st.className = "small fw-semibold text-danger mt-2";
        st.textContent = "Please choose a PDF file first.";
        return;
      }
      st.className = "small fw-semibold text-muted mt-2";
      st.textContent = "Parsing PDF...";
      try {
        parsedPacks = await parseClassProgramPdf(file);
        renderPdfPreview();
        st.className = parsedPacks.length ? "small fw-semibold text-success mt-2" : "small fw-semibold text-danger mt-2";
        st.textContent = parsedPacks.length
          ? `Found ${parsedPacks.length} sections. Review below and click "Generate Codes for Selected".`
          : "No class schedules could be detected in this PDF.";
      } catch (e) {
        st.className = "small fw-semibold text-danger mt-2";
        st.textContent = "Failed to parse PDF: " + e.message;
      }
    };

    document.getElementById("btnGenerateBatch").onclick = async () => {
      const st = document.getElementById("pdfStatus");
      const pin = document.getElementById("pdfEditPin").value.trim();
      const selected = [...document.querySelectorAll(".pdf-row-chk:checked")].map(c => parseInt(c.dataset.idx, 10));
      if (!selected.length) return;
      let okCount = 0;
      st.className = "small fw-semibold text-muted mt-2";
      st.textContent = `Generating ${selected.length} class codes...`;
      for (const idx of selected) {
        const p = parsedPacks[idx];
        try {
          const res = await fetch(SCHEDULE_API + "?action=save", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              code: p.code || "",
              class_name: p.class_name,
              adviser_name: p.adviser_name,
              edit_pin: pin,
              items: p.items
            })
          });
          const out = await res.json();
          if (out.ok) {
            p.code = out.code;
            okCount++;
            document.getElementById("pdfCodeCell_" + idx).innerHTML = `<span class="badge bg-success">${out.code}</span>`;
          }
        } catch (e) {}
      }
      st.className = "small fw-semibold text-success mt-2";
      st.textContent = `Generated ${okCount} / ${selected.length} class codes!`;
      loadExistingPacks();
    };

    loadBuildings();
    loadExistingPacks();
    renderItems();
    </script>
</body>
</html>
