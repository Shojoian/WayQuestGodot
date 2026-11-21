# Free Build Server Sandbox (Phase 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every COC 3.6 to 3.9 server job can be done inside plain Free Build, from any of the three
PCs, in any order, with real errors instead of a checklist.

**Architecture:** A new Free Build node, `FreeServerJobs`, owns four helpers. Each helper is an
inner class extending one mission script (Coc36Web, Coc37Files, Coc38Printer, Coc39Report), with
the mission parts switched off. `FreePcs`, which is already the Free Build `_coc3_stage`, passes
the stage hooks (Tools lines, Start menu, cmd, browser, room targets) to `FreeServerJobs`. One
gated line in `COC_BaseScript._render_add_roles_wizard_page` lets Free Build add its roles to the
wizard.

**Tech Stack:** Godot 4.7 GDScript. Tests are headless-capable SceneTree probe scripts run with
`Godot_v4.7-stable_win64_console.exe -s`.

**Spec:** `docs/superpowers/specs/2026-11-22-free-build-sandbox-design.md`

## Global Constraints

- Code runs only when `is_free_build and not Global.is_random_quest` (plain Free Build). FreePcs
  exists only there.
- Do not edit `Scripts/coc3/*`, `scenes/ServerScene.tscn` or `scenes/COC_1/COC_Base.tscn`.
- No Task Progress, no `finish_when_done`/`complete`, no `Global.update_quest_progress`, no lock
  and no room blinking (`flash`/beacon) from the helpers.
- Job sheet values, verbatim: `circuit.local`, `CircuitSite`, `www.circuit.local`, `192.168.2.2`,
  `192.168.2.20`, `CircuitPrinter`, `\\PC_1\CircuitPrinter`, `Students`, `Faculty`,
  `StudentsPolicy`.
- Error texts, verbatim:
  - `"%s is not installed on PC_1. Add the %s role in Server Manager first."` (tool, role)
  - `"Open this on PC 1, the server."`
  - `"Cannot connect to PC_1. Check this PC's network cable."`
  - `"This computer is not in the circuit.local domain."`
  - `"The printer is offline."`
- PC numbers used everywhere: 0 = PC_Main, 1 = PC 1 (server), 2 = PC 2 (client).
- Commits: none. The user commits only when they ask. Each task ends with a `git status` check
  instead.
- After every test run, restore the saves:
  `cp "$S/userdata_backup_playtest/"*.* "$APPDATA/Godot/app_userdata/WayQuest/"`.

## Review Focus

- **Router Admin on PC_Main still works after the browser hook.** `192.168.1.1` must render the
  router pages. Only `www.circuit.local` and `192.168.2.2` go to the sandbox. Test in Task 4.
- **Screen switching.** Open IIS on PC 1, ESC out, open the PC 2 screen and open IIS there. The
  window must draw on PC 2's screen, with no error from a freed root. Test in Task 3.
- **Printer turned off after it was added.** Print Test Page must show "The printer is offline.",
  and no page may appear. Test in Task 5.
- **Free Build reloaded (Workshop restart or Exit Activity).** Roles, printer light and the page in
  the hand all start clean. Test in Task 6.
- **Mobile 1200x540.** The error box and the Job Sheet fit inside the screen and close with their
  button. Test in Task 1 (mobile run).

---

### Task 1: FreeServerJobs node, helpers, error box, Job Sheet

**Files:**
- Create: `Scripts/free_build/FreeServerJobs.gd`
- Modify: `Scripts/free_build/FreePcs.gd`: `setup()` at about line 48, plus a new `current_pc()`
- Test: `C:/Users/tamay/AppData/Local/Temp/claude/3df0b424dc61ee5b/1ee7075c-798c-4543-97da-5dea52eff609/scratchpad/probe_sandbox.gd`

**Interfaces:**
- Produces, in `FreeServerJobs.gd` (`extends Node`, no `class_name`):
  - `var stage: Node` (FreePcs) and `var host: Node` (`stage.host`).
  - `var web; var files; var printer; var report` hold the four helper instances.
  - `const ROLES := {"iis": "Web Server (IIS)", "files": "File Server", "print": "Print and Document Services"}`
  - `func setup(s: Node) -> void`
  - `func is_installed(key: String) -> bool`
  - `func install(key: String) -> void`: sets the helper's flag (`web.iis_installed`,
    `files.role_done`, `printer.role_done`) through the helper's `on_role_installed()`.
  - `func screen() -> Control`: the open PC screen, `stage.pc_root(1)` or else `stage.pc_root(2)`,
    or `null`.
  - `func show_error(title: String, text: String) -> void`: a light window (`UI.light_window`, the
    same one as the COC 3 forms) named `"FreeServerError"` on `screen()`, with the text and an OK
    button that frees it.
  - `func open_job_sheet() -> void`: a light window `"FreeJobSheet"` that lists every job sheet
    value from Global Constraints, one line each, with what it is for.
- Produces, in `FreePcs.gd`:
  - `var jobs: Node`
  - `func current_pc() -> int`: 0 when `_main_open` and `pc_root(1)`; 1 when `pc_root(1)`; 2 when
    `pc_root(2)`; -1 when no screen is open.
- Each helper inner class (`class Web extends "res://Scripts/coc3/Coc36Web.gd"`, and likewise
  `Files`, `Printer`, `Report`) overrides:
  - `setup(h)`: only `setup_kit(h)`, then `set_process_input(false)`.
  - `aim()`: `targets = []`.
  - `_job_progress()`: `pass`.
  - `refresh_tracker()` and `place_tracker()`: `pass`.
  - `pc_root(_pc) -> Control`: return the open screen (overlay 1's `PC1MonitorRoot`, or else
    overlay 2's `PC2MonitorRoot`).
  - `Printer.setup` also sets `switch_plugged = true` and `printer_plugged = true`.

- [ ] **Step 1: Write the failing test.** `probe_sandbox.gd` opens `Global.FREE_BUILD_SCENE` with
  `is_free_build = true`, the same way `probe_printer.gd` `_open("free")` does, then waits 9 s.

  It defines these probe helpers, which later tasks use:
  - `_error_text() -> String`: the text of the label in `screen()`'s `FreeServerError` window, or
    `""`.
  - `_call_tool(id)`: calls the Callable of that id from `jobs.tool_entries()`.
  - `_call_start(pc, label)`: calls the entry with that label from
    `stage.desktop_entries(stage.pc_root(1 if pc != 2 else 2))`.
  - `_find_check(root, text) -> CheckBox`: the first CheckBox under `root` whose text is `text`.
  - `_press_print_test()`: opens PC 2's Printers window, emits `pressed` on `ShareConnect` once
    `SharePath` holds `\\PC_1\CircuitPrinter`, then emits `pressed` on `PrintTest`.

  Checks:

```gdscript
var stage = host._coc3_stage
var jobs = stage.get("jobs")
_check("jobs node exists", jobs != null)
_check("four helpers", jobs.web != null and jobs.files != null and jobs.printer != null and jobs.report != null)
_check("no role installed at start", not jobs.is_installed("iis") and not jobs.is_installed("files") and not jobs.is_installed("print"))
jobs.install("iis")
_check("install iis", jobs.is_installed("iis") and jobs.web.iis_installed)
_check("no quest progress saved", Global.get_quest_progress(36) == before_36)   # read before_36 before install
_check("no tracker panels", host.find_children("*TaskTracker*", "", true, false).is_empty() and jobs.web._tracker == null)
stage.open_pc(1); await _wait(4.0)    # boot screens
jobs.open_job_sheet()
_check("job sheet on PC 1", stage.pc_root(1).get_node_or_null("FreeJobSheet") != null)
jobs.show_error("IIS Manager", "x")
var box := stage.pc_root(1).get_node_or_null("FreeServerError") as Control
_check("error box fits the screen", box != null and Rect2(Vector2.ZERO, stage.pc_root(1).size).encloses(box.get_rect()))
stage.close_pc(); stage.open_pc(2); await _wait(4.0)
_check("current_pc is 2", stage.current_pc() == 2)
jobs.open_job_sheet()
_check("job sheet on PC 2", stage.pc_root(2).get_node_or_null("FreeJobSheet") != null)
```

- [ ] **Step 2: Run the test and check that it fails.**

  Run, from `D:/Projects/WayQuestGodot/WayQuest` (bash):
  `timeout 400 $G --path . --rendering-driver opengl3 --resolution 1280x720 -s "$S/probe_sandbox.gd" > "$S/full/sandbox_pc.txt" 2>&1; grep "\[F\]" "$S/full/sandbox_pc.txt"`

  Expected: `FAIL jobs node exists`.

- [ ] **Step 3: Implement the interfaces above.**
  - In `FreePcs.setup()`, after `aim()`:
    `jobs = preload("res://Scripts/free_build/FreeServerJobs.gd").new(); jobs.name = "FreeServerJobs"; add_child(jobs); jobs.setup(self)`.
  - `FreeServerJobs.setup` creates each helper with `.new()`, `add_child`, then `helper.setup(host)`.

- [ ] **Step 4: Run the test on PC, then mobile, and check that it passes.**
  - PC: same command as Step 2. Expected: every `[F]` line is PASS, and `grep -c "SCRIPT ERROR"`
    gives 0.
  - Mobile: add `WAYQUEST_MOBILE_UI=1` and `--resolution 1200x540`, and write to
    `sandbox_mob.txt`. Same expectation.

- [ ] **Step 5: Check the files.** `git status --short Scripts/` shows only `FreePcs.gd` modified
  and `FreeServerJobs.gd` new, besides the files that were already modified. Restore the saves.

### Task 2: Add Roles offers IIS, File Server and Print Server, in any order

**Files:**
- Modify: `Scripts/COC_BaseScript.gd`, `_render_add_roles_wizard_page` at about line 23649 (the
  Free Build early-return branch only)
- Modify: `Scripts/free_build/FreePcs.gd` (passes the call through)
- Modify: `Scripts/free_build/FreeServerJobs.gd`
- Test: `probe_sandbox.gd` (append)

**Interfaces:**
- Consumes: `jobs.install(key)` and `jobs.is_installed(key)` (Task 1).
- Produces:
  - `FreePcs.free_roles_page(page: int, container: VBoxContainer, state: Dictionary) -> void`
    forwards to `jobs.roles_page(page, container, state)`.
  - `jobs.roles_page(...)`, by page:
    - page 3: one CheckBox per `ROLES` entry, inserted before the base page's last child (its
      spacer). Its text is the role name, plus `" (Installed)"` and disabled when installed. It is
      bound to `state["free_" + key]`.
    - page 6: one Label listing the checked roles.
    - page 7: after `get_tree().create_timer(2.1)`, call `install(key)` for each checked role, and
      add a Label `"Installed on PC_1: <names>."`.
- `COC_BaseScript` change: in the branch that calls
  `super._render_add_roles_wizard_page(container, state, dialog)`, add right after that call:
  `if is_free_build and not Global.is_random_quest and _coc3_stage and _coc3_stage.has_method("free_roles_page"): _coc3_stage.free_roles_page(int(state["current_page"]), container, state)`.

- [ ] **Step 1: Write the failing test.** Drive the wizard: open PC 1, call
  `host._open_pc1_add_roles_wizard()`, and step `state["current_page"]` with the wizard's Next
  button (find it by its text `"Next"` inside `host.pc1_add_roles_wizard`). Tick only the IIS
  CheckBox on page 3. Then:

```gdscript
_check("iis offered", _find_check(wizard, "Web Server (IIS)") != null)
_check("only iis installed", jobs.is_installed("iis") and not jobs.is_installed("files") and not jobs.is_installed("print"))
# reopen the wizard, tick Print then File in that order, finish
_check("print + files installed in any order", jobs.is_installed("print") and jobs.is_installed("files"))
_check("installed role shows as installed", _find_check(wizard, "Web Server (IIS) (Installed)").disabled)
```

- [ ] **Step 2: Run the test and check that it fails.** Expected: `FAIL iis offered`.
- [ ] **Step 3: Implement the interfaces above.** If the base wizard keeps Next disabled on page 3
  until AD DS is ticked, Free Build's page-3 code also enables Next whenever one `free_` role is
  ticked: `next_btn.disabled = false` on toggle. Find the button by text `"Next"` in `dialog`.
- [ ] **Step 4: Run the test and check that it passes (PC and mobile),** with 0 SCRIPT ERROR.
- [ ] **Step 5: Run the COC 3.6 mission test** to prove the gated line is inert there.
  - Delete `quest_progress.dat` first, then run `play_coc36.gd` as `run_missions.sh` does.
  - Expected: `pass=22 fail=0 script_errors=0`.
  - Restore the saves.

### Task 3: Server tools on every PC, with the real errors

**Files:**
- Modify: `Scripts/free_build/FreeServerJobs.gd`
- Modify: `Scripts/free_build/FreePcs.gd`: `desktop_entries`, `_main_apps`, `_pc1_apps`,
  `_pc2_apps`, plus new `tool_entries` and `tool_visible`
- Test: `probe_sandbox.gd` (append)

**Interfaces:**
- Consumes: `screen()`, `show_error()` and `is_installed()` (Task 1); `stage.current_pc()` and
  `stage.link_ok(pc)` (existing).
- Produces:
  - `jobs.tool_entries() -> Array`: six `[id, text, Callable]` with the mission ids and texts:
    - `ToolsIIS` → `web.open_iis`, needs `iis`
    - `ToolsDNS` → `web.open_dns`, needs AD DS (`Global.pc1_ad_ds_installed`, role name
      `"Active Directory Domain Services"`)
    - `ToolsFiles` → `files.open_manager`, needs `files`
    - `ToolsPrint` → `printer.open_print`, needs `print`
    - `ToolsGPO` → `report.open_gpo`, needs AD DS
    - `ToolsHealth` → `report.open_health`, needs nothing

    Each Callable goes through `run_tool(id)`. The tool names used in errors are, in the same
    order: `IIS Manager`, `DNS Manager`, `File and Storage Services`, `Print Management`,
    `Group Policy Management` and `Server Health`.
  - `jobs.run_tool(id: String) -> void`, in this order:
    1. If `stage.current_pc() != 1 and not stage.link_ok(stage.current_pc())`: show
       `"Cannot connect to PC_1. Check this PC's network cable."`.
    2. Else, if the role is missing: show the not-installed error with the tool name and role
       name.
    3. Else, open the tool.
  - `jobs.start_entries(pc: int) -> Array`: Start menu lines `[icon, label, Callable]` added to
    every PC:
    - "Server Manager", "Add Roles and Features", "Active Directory Users and Computers" and
      "DHCP". On PC 2 these show `"Open this on PC 1, the server."`. On PC_Main and PC 1 they call
      the existing host openers, which draw on `PC1MonitorRoot`.
    - The six tools through `run_tool`.
    - "Job Sheet".
  - `FreePcs.tool_entries()` returns `jobs.tool_entries()`, and `FreePcs.tool_visible(_id)`
    returns `true`. Coc3Pc's `_job_tools` then lists them in Server Manager's Tools menu, never
    greyed out.
  - Start menu: `_main_apps`, `_pc1_apps` and `_pc2_apps` each append `jobs.start_entries(pc)`,
    except for duplicates that are already there (PC 1's own Server Manager, Add Roles, ADUC and
    DHCP lines stay).

- [ ] **Step 1: Write the failing test.** Call each Callable directly from
  `stage.desktop_entries(screen)` / `jobs.tool_entries()`:

```gdscript
# PC 1, nothing installed
_call_tool("ToolsIIS"); _check("iis not installed error", _error_text() == "IIS Manager is not installed on PC_1. Add the Web Server (IIS) role in Server Manager first.")
jobs.install("iis"); _call_tool("ToolsIIS")
_check("iis opens on PC 1", stage.pc_root(1).get_node_or_null("COC36_IIS") != null)
# PC 2 with a working link (straight cable via restore_cables({1: "straight", 2: "straight"}, "") and switch power on)
stage.close_pc(); stage.open_pc(2); await _wait(4.0); _call_tool("ToolsIIS")
_check("iis opens on PC 2 (remote)", stage.pc_root(2).get_node_or_null("COC36_IIS") != null)
_call_start(2, "Server Manager"); _check("server manager on PC 2 says use PC 1", _error_text() == "Open this on PC 1, the server.")
stage.unplug_all(); _call_tool("ToolsDNS"); _check("no link error", _error_text() == "Cannot connect to PC_1. Check this PC's network cable.")
# PC_Main with its router cable in (restore_main({"router": true, "pc": true}, "straight"))
stage.close_pc(); stage.open_main(); await _wait(4.0); _call_tool("ToolsHealth")
_check("health opens on PC_Main", stage.pc_root(1).get_node_or_null("COC39_Health") != null)   # use the form name open_health builds
_check("tools never greyed", stage.tool_visible("ToolsPrint"))
```

- [ ] **Step 2: Run the test and check that it fails.** Expected: `FAIL iis not installed error`.
- [ ] **Step 3: Implement the interfaces above.** Read each helper's form name from its `form()`
  call so the test matches. These are `COC36_IIS`, `COC36_DNS`, `COC38_Print` and the forms named
  in `Coc37Files.open_manager` and `Coc39Report.open_gpo` / `open_health`.
- [ ] **Step 4: Run the test and check that it passes (PC and mobile),** with 0 SCRIPT ERROR.
- [ ] **Step 5: `git status` check, and restore the saves.**

### Task 4: Client side — website, nslookup, shares, gpupdate, printer connect

**Files:**
- Modify: `Scripts/free_build/FreeServerJobs.gd`
- Modify: `Scripts/free_build/FreePcs.gd`: `_run_cmd`, a new `render_page`, and `_pc2_apps` /
  `_main_apps` entries
- Test: `probe_sandbox.gd` (append)

**Interfaces:**
- Consumes: `run_tool` and `start_entries` (Task 3).
- Produces:
  - `jobs.domain_member(pc: int) -> bool`: `pc == 1 or (pc == 2 and Global.pc2_domain_joined)`.
  - `jobs.run_cmd(pc: int, line: String) -> String`:
    - `nslookup www.circuit.local` and `ping www.circuit.local` go to `web.run_cmd(line)` when
      `stage.link_ok(pc)` is true. Otherwise they return the existing `NO_REPLY` (ping) or
      `"*** Can't find server: network cable unplugged\n"` (nslookup).
    - `gpupdate /force` returns `"This computer is not in the circuit.local domain.\n"` when not
      `domain_member(pc)`, else `report.run_cmd(line)`.
    - Any other line returns `""`.
  - `FreePcs._run_cmd`: first `var own := jobs.run_cmd(pc, text)`. If it is not `""`, print it and
    return. The existing branches stay as they are.
  - `jobs.render_page(url: String, panel: PanelContainer) -> bool`:
    - Only when the cleaned url is `www.circuit.local` or `192.168.2.2`. On no link, draw "This
      site can't be reached" / "Network cable unplugged" and return true. Otherwise return
      `web.render_page(url, panel)`.
    - Return false for every other url.

    `FreePcs.render_page(url, panel)` returns `jobs.render_page(url, panel)`.
  - Start menu, on every PC:
    - "WaysBrowser": PC 1 and PC 2 get `host._open_waysbrowser_gui(root)`; PC_Main keeps its own
      browser line.
    - "File Explorer": PC 2 calls `files.open_files(root)`; PC_Main shows the domain error; PC 1
      is left out.
    - "Printers": PC 2 calls `printer.open_printers()`; PC_Main shows the domain error.
  - `Files.open_files` is used as is: it checks `PC2MonitorRoot`.

- [ ] **Step 1: Write the failing test.**

```gdscript
# PC 2, link on, nothing set up
_check("nslookup fails before DNS", jobs.run_cmd(2, "nslookup www.circuit.local").contains("Non-existent domain"))
jobs.web.dns_done = true; jobs.web.iis_installed = true; jobs.web.site_done = true
_check("nslookup works", jobs.run_cmd(2, "nslookup www.circuit.local").contains("Address:  192.168.2.2"))
_check("router admin untouched", not jobs.render_page("192.168.1.1", PanelContainer.new()))
var p := PanelContainer.new(); add_child(p)
_check("website shows", jobs.render_page("www.circuit.local", p) and p.find_child("BrowserPage", true, false) != null)
_check("gpupdate on PC_Main refused", jobs.run_cmd(0, "gpupdate /force") == "This computer is not in the circuit.local domain.\n")
Global.pc2_domain_joined = true
_check("gpupdate on PC 2 answers", jobs.run_cmd(2, "gpupdate /force").begins_with("Updating policy"))
stage.unplug_all()
_check("nslookup with no cable", jobs.run_cmd(2, "nslookup www.circuit.local").contains("network cable unplugged"))
```

  Also open PC_Main, call its "Router Admin (192.168.1.1)" entry, and check that the router login
  page node the browser normally builds is present. Read the node name from
  `_open_waysbrowser_gui`.
- [ ] **Step 2: Run the test and check that it fails.**
- [ ] **Step 3: Implement the interfaces above.**
- [ ] **Step 4: Run the test and check that it passes (PC and mobile),** with 0 SCRIPT ERROR.
- [ ] **Step 5: `git status` check, and restore the saves.**

### Task 5: Printer in the room: power, offline error, print, collect, print again

**Files:**
- Modify: `Scripts/free_build/FreeServerJobs.gd` (`Printer` inner class and room methods)
- Modify: `Scripts/free_build/FreePcs.gd`: `aim`, `try_interact`, `holding`, `step`,
  `_room_prompt`
- Test: `probe_sandbox.gd` (append)

**Interfaces:**
- Consumes: the printer nodes in `FreeBuild_COC_Base.tscn`: `NetworkPrinter`,
  `Printer_Power_Button`, `Printer_Light` and `Printer_Paper_Out`.
- Produces:
  - `jobs.room_targets() -> Array`:
    - Always `["printer_power", Printer_Power_Button position, 1.1, "Turn off the printer" / "Turn on the printer"]`.
    - Plus `["page", Printer_Paper_Out position, 1.2, "Collect the printed page"]` while a page
      waits.
  - `jobs.room_action(id: String) -> bool`: true when it handled the id.
    - `printer_power` toggles `printer.printer_on`. On: `host.coc3_printer_light()` and the
      `Glow` node visible. Off: `Glow` hidden.
    - `page` calls `printer.room_action("page")`. After 2.5 s it frees the page and sets
      `printer.printed = false` and `printer.collected = false`, so the student can print again.
  - `jobs.holding() -> bool`: `printer.holding()`, true only while the page is in the hand.
  - Add Printer while the printer is off keeps the mission window's own red note ("No printer
    answers at that address. Check its cable and power in the room."). It says the same as the
    spec's line, and keeping it means no edit to `Scripts/coc3`.
  - `Printer._fill_client(list)` override: the "Print Test Page" button shows
    `"The printer is offline."` through `jobs.show_error`, without printing, when
    `not printer_on`. Otherwise it keeps the mission behaviour.
  - `FreePcs`:
    - `aim()` appends `jobs.room_targets()`.
    - `try_interact()` asks `jobs.room_action(looked)` before its own branches.
    - `holding()` ORs `jobs.holding()`.
    - `step()` re-aims when the printer state key changes.

- [ ] **Step 1: Write the failing test.**

```gdscript
jobs.install("print"); jobs.printer.added = true; jobs.printer.connected = true
jobs.room_action("printer_power"); _check("printer on", jobs.printer.printer_on and host.find_child("Printer_Light", true, false).get_node("Glow").visible)
jobs.room_action("printer_power"); _check("printer off", not jobs.printer.printer_on and not host.find_child("Printer_Light", true, false).get_node("Glow").visible)
# PC 2 Printers window: press PrintTest
_press_print_test(); _check("offline error", _error_text() == "The printer is offline." and not jobs.printer.printed)
jobs.room_action("printer_power"); _press_print_test()
_check("page printed", jobs.printer.printed and jobs.room_targets().any(func(t): return t[0] == "page"))
jobs.room_action("page"); _check("page in hand", jobs.holding()); await _wait(3.0)
_check("page put away, can print again", not jobs.holding() and not jobs.printer.printed)
_press_print_test(); _check("second page printed", jobs.printer.printed)
```

- [ ] **Step 2: Run the test and check that it fails.**
- [ ] **Step 3: Implement the interfaces above.**
- [ ] **Step 4: Run the test and check that it passes (PC and mobile),** with 0 SCRIPT ERROR.
- [ ] **Step 5: `git status` check, and restore the saves.**

### Task 6: Reset on reload and full regression

**Files:**
- Test: `probe_sandbox.gd` (append), `probe_freebench.gd`, `probe_printer.gd`, `play_coc3.gd`,
  `play_coc36.gd`, `play_coc379.gd` and `play_coc11.gd` (existing, in the scratchpad)

- [ ] **Step 1: Write the reload test.** Install `iis`, turn the printer on, print, and collect.
  Then call `FreeActivities.back_to_free_build(self)` (as `probe_printer.gd` does) and wait 10 s:

```gdscript
_check("roles reset", not jobs2.is_installed("iis"))
_check("printer off after reload", not jobs2.printer.printer_on and host2.find_child("Printer_Light", true, false).get_node_or_null("Glow") == null)
_check("hand empty after reload", not jobs2.holding())
```

- [ ] **Step 2: Run it and check that it passes.** The state lives in nodes that the reload frees,
  so this needs no new code. If it fails, the fix goes in `FreeServerJobs` only.
- [ ] **Step 3: Run the regression set and check the expected results.** Delete
  `quest_progress.dat` before each COC 3 run, and restore the saves after each run.
  - `probe_freebench.gd`, PC and mobile: 51/51 each.
  - `probe_printer.gd`: 42/42.
  - `play_coc3.gd`: 47/0.
  - `play_coc36.gd`: 22/0.
  - `play_coc379.gd`: 47/0.
  - `play_coc11.gd`: 87/0.
  - Every run: 0 SCRIPT ERROR.
- [ ] **Step 4: Confirm what changed.** `git diff --stat` lists only `FreePcs.gd`,
  `COC_BaseScript.gd` (the one gated line, plus the earlier printer work) and the new
  `FreeServerJobs.gd`. `git status` shows `Scripts/coc3/` and `scenes/ServerScene.tscn`
  unchanged.
