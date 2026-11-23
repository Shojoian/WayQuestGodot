# Free Build sandbox: every app, any order, real errors

Date: 2026-11-22. Status: waiting for approval. Phase 1 is the part to build now.

## Intent

The user wants Free Build to be a real sandbox: a student can start anything in any order. No
checklist and no fixed process. When the student does something wrong, or does it before what it
needs is ready, the game answers with an error, the way real Windows does. The user's example: the
apps of PC_Main, PC 1 and PC 2 are all on a PC, so nothing forces the student to walk a set path.

The user asked Claude to pick the best way to do it, so every rule below is Claude's call unless it
is marked as the user's.

## Goals

- Every COC 3 server job (3.6 to 3.9) can be done inside the Free Build room, in any order.
- The same server tools are on all three PCs (PC_Main, PC 1, PC 2).
- Wrong or early actions give a clear, real-looking error that says what is missing.
- Nothing outside plain Free Build changes. This is the user's #1 rule.

## Non-goals and anti-goals

- No Task Progress, no step hints, no progress saved, no completion popup and no game lock in
  Free Build.
- The guided practice (Activity List) stays as it is.
- Anti-goal: any change to the COC 3 missions, ServerScene, Random Quest or the other missions. If
  COC 3.6 to 3.9 behave even slightly differently after this, the work has failed.
- Anti-goal: a second copy of the COC 3 windows. The mission windows are reused.

## Approaches considered

- **A. Reuse the COC 3.6 to 3.9 windows as Free Build helpers.** The user picked this. The same
  windows, with their own red error notes, run without the mission parts.
- B. New simple windows for Free Build. Turned down: double code, and a different look from the
  missions.
- C. Activity List only. Turned down: the student leaves the room for ServerScene.

## Change on 2026-11-23 (the user's call)

Rule 1 below is replaced. Each PC lists only the software that runs on it, in Start menu folders:
- **PC 1, the server:** a Server Tools folder (all ten server windows) and a Network folder, plus
  Command Prompt, Run, Job Sheet and Shut Down.
- **PC_Main, the workgroup workstation:** System, Network and Files folders holding its COC 1, 2 and 4
  tools, plus Command Prompt, Run and Shut Down. No server tools, and no Printers, since it is not in
  the domain.
- **PC 2, the domain client:** System and Network folders (Printers is in Network), plus Command
  Prompt, Job Sheet and Shut Down. No server tools.

The not-installed, no-link and domain errors still apply. Remote server administration is gone.

## The rules of the sandbox (Claude's calls)

1. **Server tools work on every PC and always manage PC_1, the server.** On PC 1 they work
   locally; on PC_Main and PC 2 they work like remote administration (RSAT). Window titles say
   PC_1, so it is clear which server changes. Remote use needs that PC's own network link
   (rule 5). Reason: the user wants the apps on every PC, and
   remote management is real-world practice. If a shared window opener cannot draw on another
   PC's screen, that one tool stays PC 1 only and shows: "Open this on PC 1, the server."
2. **Tools are always in the Tools menu.** Opening a tool whose role is not installed gives
   "<Tool> is not installed on PC_1. Add the <Role> role in Server Manager first."
3. **Add Roles offers every role, in any order:** Web Server (IIS), File Server, and Print and
   Document Services. AD DS, DHCP and DNS stay installed, as they are in Free Build today.
4. **Client tests:**
   - The website (www.circuit.local) and `nslookup` work from any PC with a working network link.
   - Shared folders (\\PC_1\Students, \\PC_1\Faculty) and `gpupdate /force` need a computer in
     the circuit.local domain, which is PC 2. On PC_Main they give: "This computer is not in the
     circuit.local domain." The builder checks whether Free Build's PC 2 starts in the domain (it
     signs in as student1). If it does not, the same error shows until PC 2 joins the domain in
     System Properties.
5. **The room counts:**
   - A PC whose LAN cable is out, or of the wrong type, gets "Network cable unplugged" or
     "Destination host unreachable" for anything on the network. Free Build already tracks this
     (`link_ok`).
   - The printer must be on.
6. **Values come from the COC 3 job sheet:** circuit.local, CircuitSite, www.circuit.local,
   192.168.2.2, 192.168.2.20, CircuitPrinter, Students, Faculty and StudentsPolicy. A
   "Job Sheet" icon on each PC's desktop lists them, since there is no checklist. The mission
   windows' red notes stay as they are.
7. **Printer:**
   - It starts connected, with the LAN cable the user placed. Its power button turns it on and
     off, and the light shows its state.
   - Add Printer while it is off: "No printer answers at 192.168.2.20."
   - Print Test Page while it is off: "The printer is offline."
   - A printed page appears at the paper tray. Interact picks it up and reads it, and the page is
     then put away so the student can print again.
8. **Server state lasts for the Free Build visit and resets when Free Build reloads.** This is the
   same as the rest of Free Build.
9. **Not included in Phase 1:**
   - COC 3.9's clipboard checklist and signed report, because they are the mission's end report.
     Group Policy, `gpupdate` and Server Health are included.
   - Unplugging the printer's own LAN cable.

## Where the code goes

- Free Build files only:
  - `Scripts/free_build/FreePcs.gd`, which is the Free Build stage.
  - A new `Scripts/free_build/FreeServerJobs.gd`, which holds the helpers.
  - `scenes/FreeBuild/FreeBuild_COC_Base.tscn`, only if a node is needed.
- Each helper extends the mission script (Coc36Web, Coc37Files, Coc38Printer, Coc39Report) and
  turns off its mission parts:
  - no tracker
  - no automatic screen opening
  - no `finish_when_done` / `complete`
  - no blinking room targets
  - no progress saving

  Its windows draw on the screen that is open.
- `FreePcs` passes the stage hooks to the helpers: roles, Tools lines, PC 2 / desktop entries,
  `render_page`, `run_cmd`, `open_files`, printer room targets and holding the page. Browser pages
  go to the helper only for www.circuit.local, so Router Admin and the COC 4 browser keep working.
- `Scripts/coc3/*` is not edited. If a shared function in `COC_BaseScript.gd` or
  `pc_assembly.gd` must change, the change runs only when `is_free_build and not
  Global.is_random_quest`. COC 3 mission tests must prove that nothing changed.

## Testing

- The Free Build suite (51 checks) on PC and mobile.
- New sandbox checks:
  - each server tool on each PC
  - each "not installed yet" error
  - roles in a mixed order
  - the website, nslookup, shares, gpupdate and the PC_Main domain error
  - the printer off and on, and printing twice
  - an unplugged cable error
  - no Task Progress, popup or lock
- COC 3.6, 3.7 to 3.9, COC 3 and COC 1.1 mission tests unchanged, and Random Quest still opens.
- Saves restored after every run.

## Later phases (each with its own design when its turn comes)

- Phase 2: check in the room the items not yet verified: BIOS (1.3), utilities and drivers (1.5),
  testing (1.6), repeater (2.5) and recovery (4.6). Fix what is missing.
- Phase 3: COC 4.7 to 4.9 (maintenance plan, fault diagnosis, 5S) in the room.
- Phase 4: the workstation tools of COC 1, 2 and 4 (Device Manager, Windows Update and the rest)
  on PC 1 and PC 2 as well. Each PC needs its own state for them, which is why this phase is
  separate.

## Left to the builder

- Exact error wording, kept short and Windows-like.
- How each hook is passed through, and the order the helpers are created in.
- The Job Sheet window's layout, using the same light window as the COC 3 forms.
