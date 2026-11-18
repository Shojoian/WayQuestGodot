# First-person, touch controls and NPC setup

Everything below is plain scenes and scripts, so you can wire it up in the editor without writing code.

## What was added

| Piece | Files |
|---|---|
| Input actions | `project.godot` → `[input]` (Project Settings → Input Map) |
| Movement/look component | `Scripts/player/FirstPersonController.gd` (`FirstPersonController`) |
| Touch UI | `scenes/player/touch_controls.tscn`, `Scripts/player/TouchControls.gd`, `TouchJoystick.gd`, `TouchLookPad.gd` |
| First-person arms | `scenes/player/viewmodel_arms.tscn`, `Scripts/player/ViewmodelArms.gd` |
| Ready-made player | `scenes/player/fp_player.tscn`, `Scripts/player/FPPlayer.gd` |
| NPC | `scenes/npc/npc_base.tscn`, `Scripts/npc/NPC.gd`, `StateMachine.gd`, `states/NPC*State.gd` |
| Demo level | `scenes/demo/fp_npc_demo.tscn` (open it and press F6) |

The shared simulator scenes (`pc_assembly`, `tutorial`, `quest`, `waysimulator`, `ServerScene`, `COC_Base`) already use the new pieces through `Scripts/pc_assembly.gd`; they need no editor changes.

## Input actions

`move_forward/back/left/right` (WASD, arrows, left stick), `look_up/down/left/right` (right stick, touch look pad), `jump` (Space), `sprint` (Shift), `interact` (E), `use_tool` (F).

Touch controls press these same actions, so any script that reads `Input.get_vector("move_left", ...)` or `event.is_action_pressed("interact")` works with keyboard, gamepad and touch without changes. `ui_*` actions are untouched and still drive menus.

## Using the player in a new level

1. Drop `scenes/player/fp_player.tscn` into your level (any `Node3D`).
2. Make sure the level has a floor with a `StaticBody3D` collider.
3. Run. Mouse is captured on desktop; Esc releases it.

Player options (select the `Player` node → Inspector):
- `Mouse Sensitivity`
- `Force Touch Controls`: shows the on-screen controls on desktop for testing.

Movement tuning lives on the child `FPController` node: walk/sprint speed, jump velocity, acceleration, look rate, head-bob.

### Adding the controller to an existing CharacterBody3D

1. Add a child `Node` named `FPController` under your `CharacterBody3D` and attach `Scripts/player/FirstPersonController.gd`.
2. In the Inspector set `Body` to the CharacterBody3D and `Camera` to its `Camera3D`.
3. From your player script, call `$FPController.physics_step(delta)` in `_physics_process` and `$FPController.apply_look(event.relative * sensitivity)` for captured-mouse motion.

`pc_assembly.gd` creates this node automatically in `_ready()` if it is missing.

## Touch controls

- Add `scenes/player/touch_controls.tscn` anywhere in the scene tree (it is its own `CanvasLayer`). `FPPlayer` and `pc_assembly.gd` do this for you on mobile or when forced.
- Left side: floating joystick (`move_*`). Right side: drag anywhere to look (`look_*`). Buttons: Jump, Sprint (toggle), Interact, Use tool.
- Each control tracks its own finger, so moving, looking and pressing buttons work at the same time.
- Show/hide a button from code: `touch.show_button("interact", true)` (names: `jump`, `sprint`, `interact`, `use_tool`, `stand_up`, `place_part`). Change the Interact icon with `touch.set_interact_label("Sit Down")`.
- Test on desktop: tick `Force Touch Controls` on the `Player` node (or on a `pc_assembly`-based scene root). The project already has `emulate_touch_from_mouse` enabled, so the mouse acts as one finger.
- To restyle: edit the textures on `Pad`, `Nub` and the buttons in `touch_controls.tscn`.

## Arms / hands

`ViewmodelArms` follows the camera, bobs while walking, sways when you look around, lifts on jump and dips on landing. It draws on top of the world (no depth test), so it never clips through walls.

Swap in a real model:
1. Import a rigged arms `.glb` (for example from Mixamo).
2. Select the `ViewmodelArms` node and set `Model Scene` to it.
3. Give its `AnimationPlayer` clips named `Rest`, `Grab.R`, `Grab.L` and `Use`. These are the names `pc_assembly.gd` already requests when you hold an item.

## Holding items

Held items live in the hand sockets of `ViewmodelArms` (`right_socket` / `left_socket`), so they follow the arms' bob, sway and jump.

- `arms.attach_item(item, "usb")` puts a node in the hand using the grip preset in `GRIP_PRESETS` (position, rotation, scale, which hand). Pass your own dictionary as `grip` to override. `arms.detach_item(item)` removes it.
- `pc_assembly.gd` does this for the USB drive, the RJ45 cable and the COC 4.6 USB through `_attach_held_item(node, preset)`; it falls back to the camera when there are no arms (headless).
- To add an item: add a `GRIP_PRESETS` entry, call `attach_item`, and show/hide the node as before. The existing code switches arms to the `Grab.R` pose while an item is held.
- Not moved yet: the COC 4.4 cleaning tools (`CleaningViewmodelRoot`) still use their own camera-attached transforms and procedural swing.

## NPCs

1. Add `scenes/npc/npc_base.tscn` to a level that has a `NavigationRegion3D`.
2. Bake the navmesh: select the `NavigationRegion3D` → toolbar → **Bake NavigationMesh**. Floors/obstacles must be children of the region.
3. Add `Marker3D` nodes where the NPC should walk. On the NPC, add them to `Patrol Points` (drag each marker into the array).
4. Fill `Dialogue Lines` and `Npc Name`. Look at the NPC and press `interact` to talk; `interact`, a click or a tap advances; after the last line the NPC resumes patrolling.

States (child nodes of `StateMachine`): `Idle` → `Patrol` → `Idle`, and `Talk` when interacted with. To add a state, create a script extending `NPCState`, add it as a child of `StateMachine`, then call `transition_to(&"yourstate")` from any state. States are matched by node name, case-insensitive.

Look: by default the NPC is a low-poly procedural humanoid (`Scripts/npc/LowPolyHumanoid.gd`) with idle/walk/talk clips, so no model files are needed. Change its colours with `Body Color`, `Pants Color`, `Skin Color` and `Hair Color` on the NPC. Its hands have sockets (`humanoid.socket_r` / `socket_l`) if you want an NPC to hold something.

Swap in a real model: put the rigged model under the NPC's `Model` node. If it contains an `AnimationPlayer`, name its clips `idle` and `walk` (and optionally `talk`). The NPC then blends idle↔walk by speed automatically.

Any node in group `interactable` with an `interact(by)` method (and optionally `get_interact_prompt()`) works with `FPPlayer`'s interact ray.

## Tutorial teacher

`tutorial.gd` swaps the static teacher mesh for the animated low-poly Sophie (`Character Preset: sophie`): she idles, turns to face the player and gestures while her dialogue types. The original `teacher tutorial` node is kept as the anchor (position, sit/stand tween, collider, proximity area). To use the original static model again, untick `Use Animated Teacher` on the tutorial scene's root node.

## Notes

- The Godot editor must scan the project once so the new `class_name`s (`FirstPersonController`, `TouchControls`, `ViewmodelArms`, `NPC`, …) are registered. Open the project in the editor before running from the command line.
- `VirtualJoystick` is a built-in class in newer Godot versions, which is why the joystick script is named `TouchJoystick`.
- Removed scenes: `pc_quest.tscn` and `wayfinder.tscn` no longer exist. The code that pointed to them now checks for the file and falls back to `panoselectmodes.tscn` (or does nothing), instead of failing the scene change.
