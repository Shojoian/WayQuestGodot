# WayQuest

**Hands-On IT & Networking Computer Lab Simulator**

WayQuest is a 3D, first-person interactive training game and educational simulator for computer systems servicing, hardware assembly, operating systems, and networking. Built for students and IT trainees, players explore a virtual computer laboratory to complete modular **COC (Core of Competencies)** missions, diagnose technical faults, crimp cables, configure BIOS/OS environments, and manage enterprise network servers.

Progress, activity EXP, and quiz evaluations are synchronized with the student's WayQuest cloud account.

Built with **Godot 4** using the **GL Compatibility** renderer (OpenGL 3.3 / OpenGL ES 3.0), optimized for Windows Desktop and Android mobile devices with adaptive touch controls and dynamic hardware scaling.

---

## 🎮 Game Modes

| Mode | Description |
|---|---|
| **PC Assembly Tutorial** | Guided step-by-step workshop led by instructor Ms. Sophie with full voice-over. Learn individual components, rotate 3D hardware, crimp Ethernet cables (T568A/T568B), install WayOS, and earn a completion certificate (+50 EXP). Includes a "Skip to Assembly" option. |
| **Quests (COC Missions)** | Structured curriculum covering **COC 1.1 through COC 4.6** plus story-driven diagnostic challenges with real-time objective trackers. |
| **Free Build** | Open sandbox workstation with access to the complete parts cabinet, modular PC case assembly/disassembly, cable wiring, 5S PC cleaning tools, and client-server network testing. |
| **Random Quests** | Fast-paced diagnostic challenges brought by Sophie, John, or Marie. Features 30 practical scenarios across hardware, cabling, networking, and maintenance. Follow an animated 3D path trail to the fault, diagnose the issue, hold to repair, and earn instant EXP. |
| **Wayfinder** | Interactive 360° campus navigator and facility schedule viewer. |

---

## 📚 Curriculum & Mission Modules (COC)

* **COC 1: Assemble Computer Hardware & System Setup**
  * Safe component disassembly and reassembly (Motherboard, CPU, CPU Cooler, RAM, GPU, PSU, SSD, HDD, Front Panel).
  * Workstation 5S prep, anti-static ESD procedures, and thermal paste reapplication.
  * Bootable USB creation, BIOS/UEFI configuration (boot order, SATA AHCI mode, system clock), and OS installation (partitioning, user creation, driver initialization).
* **COC 2: Network Cable Crimping & LAN Configuration**
  * RJ45 UTP cable stripping, color ordering (T568A and T568B standards), crimping, and pin tester verification.
  * Workstation-to-router cabling, WAN and DHCP setup, Wi-Fi security (WPA2/WPA3), subnet mask, and client IP addressing.
* **COC 3: Server Room Management & Domain Services**
  * Rack servers, patch panels, switch port management, and UPS power redundancy.
  * Static IP allocation, Active Directory Domain Services (AD DS), organizational unit/user account provisioning, and joining client PCs to a domain.
* **COC 4: System Maintenance, Inspection & Troubleshooting**
  * System Restore points, drive health diagnostics, defragmentation, and disk backup imaging.
  * 5S workshop cleaning using air sprayers, anti-static brushes, microfiber cloths, and cleaning spray.
  * Troubleshooting common hardware faults (RAM reseating, PCIe auxiliary power checks, switch loops/STP broadcast storms, thermal throttling).

---

## 🎯 Assessments, Progress & Cloud Sync

* **Automated Quiz Bank**: Completing a mission triggers a targeted assessment with randomized questions corresponding to that competency domain.
* **Student Profile Dashboard**: 4-tab interface displaying Overview statistics, Quiz History, Competency Progress bars, and School Leaderboard standings.
* **Anti-Farming Protection**: Quizzes are awarded once per unique mission completion, preventing repetitive point farming.
* **Offline-Resilient Synchronization**: Local caching ensures quiz results, Random Quest scores, and EXP logs persist offline and automatically retry upload when an active internet connection is detected.

---

## 🛠️ Engine & Technical Highlights

* **First-Person Immersion**: Rigged first-person arms with contextual hand animations (pointing, pressing power switches, inserting USB drives, plugging network cables, holding tools).
* **Interactive Audio & Voiceover**: Dynamic environmental soundscapes, contextual sound effects, haptic vibration feedback on touch devices and gamepads, and Text-To-Speech (TTS) narration for character briefings.
* **Dynamic Mobile Tuner (`MobileTuner.gd`)**:
  * Automatically detects device RAM and CPU cores to apply performance tiers (**Low, Medium, High, Ultra**).
  * Adaptive 3D viewport scaling (50% to 90% resolution), vertex shading fallbacks, small object distance culling, and 2D mobile background captures for exterior campus geometry.
* **Automated Benchmarking Suite (`MobileBenchmark.gd`)**: Built-in test suite measuring frame times, 99th percentile stutter hitches, draw calls, and GPU render times across key scenes.

---

## 🕹️ Controls

### Desktop (Keyboard & Mouse)
| Key / Input | Action |
|---|---|
| `W`, `A`, `S`, `D` / Arrows | Move player |
| Mouse Move | Look around / Aim crosshair |
| `Space` | Jump |
| `Shift` | Sprint (Hold) |
| `E` | Contextual Interact (Sit at chair, talk, pick up, plug cable, inspect) |
| `F` / Left Click | Use equipped tool / Advance dialogue / Select UI |
| `1` – `4` / Scroll Wheel | Cycle through cleaning tools |
| `Q` | Put away equipped tool |
| `Tab` | Show / Hide free mouse cursor |
| `T` | Open Free Build Workshop panel |
| `P` | Open Parts Drawer (Free Build) |
| `X` | Skip active Random Quest job |
| `Esc` | Open Pause Menu / Settings |

### Mobile (Touchscreen & Gamepad)
* **Virtual Joystick (Left Screen)**: Analog movement.
* **Touch Look Pad (Right Screen)**: Smooth camera look and aiming.
* **Touch Action Buttons**: Dedicated on-screen buttons for Jump, Sprint (toggle), Context Interact (`E`), Stand Up, Place Part, and Tool Usage.
* **Touch Gestures**: Direct tap to advance dialogue, tap-to-hold for repairs, pinch/drag to inspect and rotate 3D components during lectures.
* **Gamepad Support**: Plug-and-play support for standard Bluetooth and USB controllers.

---

## 💻 System Requirements

### PC (Windows Desktop)
| Requirement | Minimum | Recommended |
|---|---|---|
| **Operating System** | Windows 10 (64-bit) | Windows 10 / 11 (64-bit) |
| **Processor** | Dual-Core 2.5 GHz (Intel Core i3 4th Gen / AMD Athlon 200GE) | Quad-Core 3.2 GHz (Intel Core i5 8th Gen / AMD Ryzen 5 2600) |
| **Memory (RAM)** | 4 GB RAM | 8 GB RAM |
| **Graphics (GPU)** | Intel HD Graphics 4400 / NVIDIA GT 730 (OpenGL 3.3 support) | NVIDIA GTX 1050 Ti / GTX 1650 / AMD Radeon RX 560 |
| **Storage** | 2.0 GB available space | 2.5 GB available space (SSD recommended) |

### Mobile (Android)
| Requirement | Minimum (30 FPS, Low Settings) | Recommended (60 FPS, Medium/High Settings) |
|---|---|---|
| **Operating System** | Android 8.0 (Oreo) or later (**64-bit OS only**) | Android 11.0 or later |
| **Architecture** | 64-bit ARM (`arm64-v8a`) | 64-bit ARM (`arm64-v8a`) |
| **Processor (CPU)** | Quad-Core 2.0 GHz (e.g., Helio G80 / Snapdragon 665) | Octa-Core 2.2 GHz+ (e.g., Snapdragon 695 / 778G, Dimensity 7050) |
| **Memory (RAM)** | 3 GB RAM (4 GB recommended for background stability) | 6 GB or 8 GB RAM |
| **Graphics (GPU)** | Mali-G52 MC2 / Adreno 610 (OpenGL ES 3.0 support) | Mali-G68 / Adreno 619 / Adreno 642L or better |
| **Storage** | 1.5 GB available storage | 2.5 GB available storage |

> *Note: 32-bit only Android devices are not supported (`armeabi-v7a` is disabled in export configuration).*

---

## 🚀 Getting Started

### Running from Source
1. Install **Godot Engine 4.3+** (Standard Build).
2. Clone this repository:
   ```bash
   git clone https://github.com/Shojoian/WayQuestGodot.git
   ```
3. Open Godot, click **Import**, select `project.godot` inside the cloned directory, and open the project.
4. Press **F5** (or the Play button) to launch from `scenes/splash_screen.tscn`.

### Exporting Builds
Export presets for **Windows Desktop** and **Android** are defined in `export_presets.cfg`:
* **Windows Desktop**: Builds an x86_64 executable.
* **Android**: Requires the Godot Android Export Templates and the Android SDK / Build Tools. Generates an `arm64-v8a` APK.

---

## 🌐 Web Backend API

WayQuest connects to the online backend API located at `https://wayquest.site/api` (`Global.api_base`):

| Endpoint | Purpose |
|---|---|
| `login.php`, `register.php` | Student and teacher authentication |
| `quizzes.php`, `quiz_submit.php` | Quiz Bank retrieval, question randomization, and score submission |
| `exp_log.php` | Activity EXP logging (PC Assembly, Crimping, OS Setup, Quests) |
| `leaderboard.php` | Global and class ranking leaderboards |
| `feedback.php` | In-game feedback and bug reporting submission |

### Quiz Bank Database Setup
To seed the quiz and quest question tables on your server:
1. Import `docs/backend/seed_quiz_bank.sql` into your MySQL database (IDs starting at `900000` to prevent overwriting custom teacher quizzes).
2. If modifying `data/quiz_questions.json` or `data/random_quests.json`, regenerate the SQL seed using:
   ```bash
   python tools/gen_quiz_seed.py
   ```

---
