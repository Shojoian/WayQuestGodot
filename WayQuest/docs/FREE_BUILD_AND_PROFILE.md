# Free Build, COC question bank and profile

## Question bank (COC quizzes)
`data/quiz_questions.json` now has 86 questions about COC 1.1 to 4.6 (4-5 each, e.g. BIOS keys for
1.3, T568B and crimping for 2.1, DHCP scopes for 3.4, ESD and 5S for 4.4) plus the 30 general ones.
Each question has `coc` ("COC 4.4" or "General"), `category`, `question`, `choices`, `answer` (index).

Pop quizzes stay random and unannounced. The scheduler avoids repeating the last 60 questions and, while
you are inside a COC quest, takes up to two questions from that COC; everything else is random.
Each correct answer is worth 10 points (+5 bonus for a perfect quiz) and is synced by `QuizSyncManager`.

## Quiz history and points (Profile)
`QuizHistory` (autoload) keeps every quiz per signed-in user in `user://quiz_history_<id>.json`:
date, points, score, which COCs the questions were about, and whether it reached the server.
Open the profile from the main menu card (**Profile**) or the pause menu (**PROFILE**):

| Tab | What it shows |
|---|---|
| Overview | name, role/class, level and XP bar, quizzes taken, quiz points, accuracy, results waiting to sync (with a Sync now button), teacher quizzes, two-step Sign out |
| Quiz History | every pop quiz with points, score, COC tags and saved/waiting status |
| COC Progress | accuracy per COC (1.1-4.6) from your quizzes |
| Leaderboard | top players by XP |

Code: `Scripts/ui/profile_screen.gd` (`ProfileScreen.open(self)`), shared styling in `Scripts/ui/UITheme.gd`.

## Free Build
Free Build now runs in the full classroom scene (`COC_Base.tscn`) with `Global.is_free_build = true`
instead of the old `pc_assembly.tscn`, so everything is available without quest gating:

- **Assembly, cabling, crimping, USB, power, BIOS / OS install monitor**: unchanged behaviour, identical
  to the old Free Build (verified with a scripted session in both scenes).
- **Server room**: UPS 1-8, UPS Main, switch and PC power buttons behave the same as before.
- **5S cleaning (new in Free Build)**: pick up the brush, cleaning spray, microfiber cloth and air sprayer
  from the desk (E), choose with 1-4 (Q puts it away), clean with F / left click / the touch Use button.
  Wrong tool on electronics is blocked with a warning. When the PC is spotless it re-dusts itself so you can
  practise again.
- **Workshop button** (top-left): travel to the workstation, tool desk, router/UPS and server switch, make
  the PC dusty again, restart Free Build, and a controls cheat sheet (keyboard or touch).

Monitor and cabling scenes return to the right scene through `Global.main_pc_scene_path()`.

The detailed COC 1.2 to 1.5 BIOS / installer simulations and the COC 2.x to 4.x monitor simulations are
still tied to their quest state machines (checklists, completion screens), so they remain in the Quests list.
Free Build uses the original BIOS and OS-install monitor.
