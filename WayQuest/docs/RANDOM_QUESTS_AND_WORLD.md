# Random Quests, parts drawer, outdoor campus and hands

## Random Quests (new mode)
Mode select → **Random Quests** (`Global.is_random_quest = true`, same room as Free Build).
`Scripts/random_quest/random_quest_manager.gd` runs the jobs; the problems live in `data/random_quests.json`
(30 problems, at least one for each of COC 1.1 to 1.5, 2.1 to 2.4, 3.1 to 3.5 and 4.1 to 4.6). Add a problem by appending an object with the same keys.

A job runs like this:
1. **Giver arrives**: Sophie, John or Marie (the problem names one) walks in from a clear spot and briefs you.
2. **Fault appears** at the PC, UPS, switch or workbench as a ⚠ marker with an animated effect:
   `smoke`, `sparks`, `flicker`, `shake`, `overheat`, `blink` (link light), `unplug` (swinging cable).
3. **Inspect**: walk close, press Interact (E) or tap *Inspect*, answer the diagnosis question.
   Wrong answers show a hint and the giver looks worried; the job pays its fixed XP when done.
4. **Repair**: done for real in the room when the job has a `repair` (see below), else hold the button (or the
   Interact key) while a repair animation plays (`wrench`, `cable`, `clean`, `swap`). The giver cheers when it is done.
5. Each job is a one-question quiz in the database; XP is graded and paid by the server (see docs/backend/README.md). Answers are recorded with category *Random Quest*.

Scoring rules:
- Only the first answer is graded. A wrong one is recorded at once, so *Skip job* or leaving does not hide it.
- *Not now* during the repair keeps the diagnosis and the progress: opening the job again goes on with the repair.
- Every job is handed out once before any repeats, also across visits (from `QuizHistory`); a new round leaves out the last `ROUND_GAP` jobs.
- Points are meant to be farmed here: every job pays each time its first answer is right, with no daily or one-time limit.
- *Next Job* works as soon as a job is done.

Real repairs (`Scripts/random_quest/random_quest_repairs.gd`, `State.WORK`): the dialog closes, the job card says the next
step, and the path leads there. Put one of these in a job as `"repair"`:

| `repair` | What the player does | Jobs | Points |
|---|---|---|---|
| `parts` | Sits at the workstation, takes the parts in `repair_parts` out of the PC (side panel first) and puts everything back | `rq-13-a`, `rq-14-b` (RAM) | 30 |
| `dust` | Takes the brush or the air sprayer from the tool desk and cleans every dust zone; the side panel is off meanwhile | `rq-44-a` | 30 |
| `crimp` | Makes a straight-through cable at the crimping table; a crossover is refused. The new cable goes to the job, so the table is ready again | `rq-21-a` | 50 |
| `power_cycle` | Turns UPS_Main off, waits 8 s, turns it on again; too early starts over | `rq-45-b` | 20 |

They pay more than the 10 to 15 points of the hold-button jobs, because they take longer. The server pays its own XP per
job. Until `docs/backend/update_random_quests.sql` has been run there it pays the old 12 to 14, so the game sends a real repair
again until the total is about right (`QuizSyncManager._top_up`: crimping 4 x 14 = 56, RAM 3 x 12 = 36, dust 2 x 14 = 28,
UPS 2 x 12 = 24). After the SQL the first reply pays everything and it is sent once; nothing has to be taken out. A `parts` job does not log a *PC Assembly*; crimping still
logs *RJ45 Crimping* once per visit, as always. If the room cannot do a repair (a missing node), the hold button is used instead.
The brush, air duster and cloth placed for COC 4 lie on the tool desk in this mode (`_place_random_quest_tools`).

Jobs only run in the Random Quests mode (plain Free Build has none). *Skip job* drops the current one.
New NPC animation clips for this: `cheer`, `worry`, `point` (in `LowPolyHumanoid`).

## Parts drawer (Free Build)
`Scripts/free_build/parts_drawer.gd`. The 🗄 tab on the left edge slides a drawer of PC parts over the HUD
and a low-poly parts cabinet against a free stretch of wall (found at start-up, clear of furniture) opens its drawer in sync. Cards show available,
locked (dependencies missing) and installed parts. Tap an available card while seated to take the part
in your hand; tap an installed card to select it for removal. Workshop → *Parts cabinet* walks you there.

## Outdoor campus
`Scripts/world/OutdoorScenery.gd` replaces the old 360° panorama sphere: sky, lawn, walkway, road, trees,
neighbouring blocks, lamps, benches, fence, a court, and `OutdoorWalker` people strolling around
(fewer on mobile). Built in `pc_assembly._setup_outdoor_scenery()`; turn off with `outdoor_scenery_enabled`.

## Keys
Tab = Workshop, P = parts drawer, X = skip the current random job, E = interact / inspect (shown on the buttons). The Free Build extras register their actions in `FreeBuildWorkshop.ensure_actions()`.

## Hands
Arms are hidden until you interact, use a tool or hold something, then slide in (`ViewmodelArms.set_shown`)
and slide away again about 1.6 s later. Held items use per-item grip presets (`GRIP_PRESETS`).

Only the dominant hand is drawn. Pause menu → Settings → Dominant hand (right or left); it is saved in `settings.dat` and applies at once. The arm rises from the bottom corner with the palm turned in, and the fingers close around held items (items are mirrored for the left hand).

## Interaction animations, room and UI polish
- **Arm actions** (`ViewmodelArms.play_action`): `Push` (lift the hand, point with the index finger, jab twice), `Insert` (USB: the item in the fist comes up to the port, turns and slides in), `Plug` (cable: reach, push, wiggle to seat), `Pickup` (reach, close the fist, lift), plus the generic `Use`. `pc_assembly._arm_action_for_interact()` picks one from what you hold and what is under the crosshair.
- **Classroom** (`Scripts/world/RoomUpgrade.gd`): neutral warm lighting (the green ceiling was sky ground-colour bounce), ceiling light panels with real lights, tiled gloss floor, baseboards, plants, bins, a working wall clock and two posters, tone mapping and glow.
- **UI**: one game-wide theme (`assets/ui/wayquest_theme.tres`, regenerate with `godot --headless --path . -s tools/build_ui_theme.gd`) and system sans fonts instead of the serif; `HudPolish` restyles the in-game HUD (pause and inventory buttons, crosshair, status bar, parts list, checklists) and shows an interaction prompt under the crosshair.
