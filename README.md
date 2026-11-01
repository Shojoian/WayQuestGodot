# WayQuest

**Version 1.0 (pre-release)**

WayQuest is a 3D, hands-on training game for computer hardware and networking. Students walk around a virtual school computer lab and complete COC missions: building and cleaning PCs, crimping network cables, installing operating systems and running a server room. Progress, XP and quiz scores are saved to the student's WayQuest account.

Built with **Godot 4** (GL Compatibility renderer). It runs on Windows desktop and Android, with touch controls on phones and tablets.

---

## Features

### Game modes
| Mode | What it is |
|---|---|
| **PC Assembly Tutorial** | Ms. Sophie teaches the PC parts and a full build, with voice-over. |
| **Quests** | COC 1.1 to 4.6 plus two story quests. Missions unlock in order; teachers and admins can open any of them. |
| **Free Build** | Sandbox with every lab activity. Only one activity runs at a time, so tasks can't break each other. |
| **Random Quests** | Sophie, John or Marie bring you a COC-based problem with an animated fault. Diagnose it, repair it and earn XP. |
| **Wayfinder** | 360° campus navigator with room schedules. |

### Missions (COCs)
- **COC 1**: hardware disassembly and assembly, bootable USB, BIOS setup, OS installation, drivers
- **COC 2**: RJ45 crimping (T568A/B), LAN and router setup, Wi-Fi security, network testing
- **COC 3**: server room work: static IP, Active Directory, users, DHCP, joining a domain
- **COC 4**: restore points, system image backup, disk maintenance, 5S cleaning, network troubleshooting, System Restore

### Quizzes and progress
- **Quiz Bank**: finishing a mission adds a quiz about that COC. A notification lets you answer now or later.
- **Profile** with four tabs: Overview, Quiz History, COC Progress and Leaderboard.
- **One quiz per mission**: each mission hands out its quiz the first time it is finished. Replaying the mission does not give another one, so points cannot be farmed.
- **Offline-safe sync**: quiz scores, Random Quest jobs and activity XP are stored on the device, sent to the server and retried until they arrive.

### Player and world
- First-person controls for keyboard and mouse, gamepad and touch (multi-touch joystick, look pad and buttons)
- Rigged first-person hands for the right or left hand. Animations: pointing and pressing, inserting a USB, plugging cables, picking items up, plus a motion for each cleaning tool.
- Animated characters (Sophie, John, Marie) and students walking around the outdoor campus
- Upgraded classroom lighting, floor and decor, and interaction prompts under the crosshair

### Missions
- Every COC opens with a **mission briefing**: what it is about, the steps, a tip and who teaches it.
- Quest 1 and Quest 2 show a **Task Progress** checklist like the COCs.

### Feel and feedback
- **Sound**: effects, room ambience and soft classroom music are generated or played in game. Feedback cues for notifications (chime plus phone or gamepad vibration), correct and wrong answers, placing parts and finishing a mission
- **Camera shake** when a part clicks in or a mission is completed, and optional **view bobbing** while walking (both can be switched off)
- **Classmates in the lab** sit at the PCs, type, wipe the case or inspect a part, make small noises, and chat when you press E: tips, trivia or random topics
- **Loading screen with tips** between sessions
- **Tool selection**: keys `1`-`4`, or the mouse wheel to cycle through the tools you have picked up

### Interface
- One modern theme across the whole game, a profile card on the main menu, a polished HUD and pause menu
- Large tap targets for touch, and landscape and portrait layouts
- **Settings** in two columns with tick boxes and radio buttons: audio, graphics, look sensitivity, dominant hand, view bobbing, camera shake, vibration, ambient sound, loading tips, display, and a **Feedback & suggestions** box

---

## Controls (desktop)
| Key | Action |
|---|---|
| `W A S D` / arrows | Move |
| Mouse | Look |
| `Space` | Jump |
| `Shift` | Sprint |
| `E` | Interact (sit, pick up, press, insert, plug) |
| `F` / left click | Use the tool in your hand |
| `1`-`4` / mouse wheel | Choose a cleaning tool, `Q` to put it away |
| `T` | Workshop (Free Build) |
| `Tab` | Show or hide the mouse cursor |
| `P` | Parts drawer (Free Build) |
| `X` | Skip the current job (Random Quests) |
| `Esc` | Pause |

On touch devices the on-screen joystick, look pad and buttons do the same, and a gamepad works too. **How to Play** in the main menu lists every control for the computer, phones and tablets, and the gamepad.

---

## Getting started

### Run from source
1. Install **Godot 4.7 or newer** (standard build).
2. Clone the repository:
   ```bash
   git clone https://github.com/Shojoian/WayQuestGodot.git
   ```
3. Open `project.godot` in Godot and press **Play** (F5). The game starts at the splash screen.

### Export
Export presets for **Windows Desktop** and **Android** are in `export_presets.cfg` (Project → Export). Android needs the Android export templates and an SDK set up in Godot.

---

## Backend

The game talks to the WayQuest web API at `https://wayquest.site/api` (`Global.api_base` in `Scripts/Global.gd`):

| Endpoint | Used for |
|---|---|
| `login.php`, `register.php` | Accounts |
| `quizzes.php`, `quiz_submit.php` | Class quizzes, Quiz Bank and Random Quest grading |
| `exp_log.php` | Activity XP (PC Assembly, RJ45 Crimping, OS Installation, quests) |
| `leaderboard.php` | Leaderboard |
| `feedback.php` | Settings: Feedback & suggestions (example in `docs/backend/feedback.php`; messages stay queued on the device until it exists) |

**One-time setup:** import `docs/backend/seed_quiz_bank.sql` into the database. Its ids start at 900000, so teacher-made quizzes on the website are never overwritten or mixed up with the game's own. Quiz Bank quizzes and Random Quest jobs are graded from these rows. Until they are imported, those points stay queued on the device. `docs/backend/README.md` has the details. After changing `data/quiz_questions.json` or `data/random_quests.json`, regenerate the seed:
```bash
python tools/gen_quiz_seed.py
```

---

## Project layout
```
scenes/            Game scenes (menus, tutorial, COC_1/COC_Base, ServerScene, ...)
Scripts/           Game code
  pc_assembly.gd       Shared first-person lab controller (all 3D scenes extend it)
  COC_BaseScript.gd    COC missions and Free Build
  player/              First-person controller, hands, touch controls
  npc/                 Characters and NPC behaviour
  quiz/                Quiz Bank, scheduler, overlay, sync
  random_quest/        Random Quests mode
  free_build/          Workshop and parts drawer
  world/               Outdoor campus and classroom upgrade
  ui/                  Theme helpers, HUD, profile
data/              Question bank and Random Quest problems
assets/            Models (incl. Blender-made arm and character parts), textures, UI theme
docs/              Setup and design notes, backend seed
tools/             Theme and quiz-seed generators
```

## Documentation
- `docs/FIRST_PERSON_SETUP.md`: player, hands, touch controls, NPCs
- `docs/FREE_BUILD_AND_PROFILE.md`: Free Build, question bank, profile
- `docs/RANDOM_QUESTS_AND_WORLD.md`: Random Quests, campus, room, animations, UI theme
- `docs/RANDOM_QUIZ_SETUP.md`, `docs/backend/README.md`: quizzes and syncing

## Known limitations
- Low-poly art style
- Tested on Windows with Godot 4.7/4.8 (Compatibility renderer). Mobile builds need a fresh export.
