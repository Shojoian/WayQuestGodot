# Random Quests, parts drawer, outdoor campus and hands

## Random Quests (new mode)
Mode select → **Random Quests** (`Global.is_random_quest = true`, same room as Free Build).
`Scripts/random_quest/random_quest_manager.gd` runs the jobs; the problems live in `data/random_quests.json`
(24 problems, at least one per COC 1.1 to 4.6). Add a problem by appending an object with the same keys.

A job runs like this:
1. **Giver arrives**: Sophie, John or Marie (the problem names one) walks in from a clear spot and briefs you.
2. **Fault appears** at the PC, UPS, switch or workbench as a ⚠ marker with an animated effect:
   `smoke`, `sparks`, `flicker`, `shake`, `overheat`, `blink` (link light), `unplug` (swinging cable).
3. **Inspect**: walk close, press Interact (E) or tap *Inspect*, answer the diagnosis question.
   Wrong answers show a hint, the giver looks worried and the job pays 3 points less per mistake.
4. **Repair**: hold the button (or the Interact key) while a repair animation plays
   (`wrench`, `cable`, `clean`, `swap`). The giver cheers when it is done.
5. Points are saved like a pop quiz: they show up in the profile history and sync to the account
   (only when logged in). Answers are recorded with category *Random Quest*.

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
