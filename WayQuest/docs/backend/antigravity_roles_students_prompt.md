# Task for Antigravity: ICT 11/12 students and ICT Faculty teachers only (page by page)

You handle the WayQuest website and backend. Do not change anything in `D:\Projects\WayQuestGodot`: the
game side (registration screen in the game) is done by the game developer after you finish. This task is
written against your own `wayquest_website_user_flows.md` and `wayquest_role_connection_map.md`.

**Ground rules:**
- Back up every live file before you replace it, and the database before any SQL.
- Ask the user before running SQL that changes rows.
- Report what you changed and how you tested it.

## The user's decisions

There is **no Grade 7 at all**: no Grade 7 students and no Grade 7 Adviser. There are only three kinds of accounts:

1. **ICT 11 Students and ICT 12 Students** (`role = 'seniorhigh_student'`, `grade_level` `'Grade 11'` or `'Grade 12'`).
2. **ICT Faculty Teachers** (`role = 'teacher'`, `department = 'ict'`).
3. **Admin.**

WayFinder (the campus map app) stays public with no login, as it is now.

## 1. Database first (ask the user before each change)

1. **Count:**
   - `grade7_student` rows;
   - teachers with `department` `'grade7'` or `NULL`;
   - students whose `grade_level` is not `'Grade 11'` / `'Grade 12'`.

   The role map says: 0 Grade 7 students, 1 teacher with `NULL`, and students saved as `'11'` / `'12'`.
2. **Normalize the grades:** `'11'` -> `'Grade 11'` and `'12'` -> `'Grade 12'`.
3. **Sections table:** `sections (section_id, grade_level, name, is_active)`, filled from the sections real students already have.
   - Report any spellings that look like the same section (e.g. "Newton" vs "newton ").
   - Make each student point to one clean section.
4. **The teacher with `department = NULL`:** ask the user whether to set them to `'ict'`.

## 2. Public pages

- **`index.php` (Target Users):** remove "Grade 7". Show "Grade 11–12 ICT Simulation" (the WayQuest app) and "Campus Navigation for everyone" (WayFinder, no account).
- **`node.php` ("Users Currently Here"):** visitors who are not logged in must not see any student's name, student number or XP. Show nothing, or only a count.

## 3. Student sign-up and sign-in

- **`student_register.php`:**
  - Grade Level: only **Grade 11** and **Grade 12**.
  - Section: a dropdown of the active sections of the chosen grade, not free text.
  - Always saves `role = 'seniorhigh_student'`.
- **`google_auth.php`, `login.php`, `student_login.php`, `/api/login.php`:** `grade7_student` is no longer accepted.
- **`/api/register.php` (the game's sign-up):**
  - Accept only `role = 'seniorhigh_student'`.
  - Accept only `grade_level` `'Grade 11'` / `'Grade 12'`, and a `section` that exists in the list for that grade.
  - Anything else gets a clear error message.
- **New public read-only API for the game's sign-up screen** (no login, no student data, active sections only). Deploy it in `/public_html/api/` and keep `/public_html/WayQuest/api/` the same:
  `GET /api/sections.php` -> `{"success": true, "sections": [{"grade_level": "Grade 11", "name": "..."}, ...]}`

## 4. Student profile (`profile.php`)

- **Labels:** the role badge says "ICT 11 Student" or "ICT 12 Student".
- **Leaderboard rank:** only among Grade 11/12 students.
- **Section:** the student can change it only through the same section dropdown (no free text). Grade stays locked.
- **"Download the App" button:** it still points to `#TODO_DOWNLOAD_URL`. Ask the user for the link; until then, hide the button.

## 5. Teacher sign-up (`teacher_register.php`)

- **Remove the "Department" choice.** Every teacher who signs up is an ICT Faculty Teacher (`department = 'ict'`).
- **Keep "Role" (Adviser / Subject Teacher) and "Assignment"** as information only. Show "Assignment" as Grade 11/12 sections picked from the section list.
- **New teachers wait for the admin:** `is_approved = 0` until the admin approves them.

## 6. ICT Faculty teacher pages

- **`teacher/index.php`:** every count, feed and Top 5 covers Grade 11/12 students only. Remove anything that says Grade 7. Remove the "ICT Faculty only" split, since every teacher is ICT now.
- **"Quizzes" tab:** the user opened it and it was **empty**. That is `teacher/quizzes.php` (the teacher's own class quizzes, which hides `[Bank]` rows).
  - Make the teacher's "Quizzes" menu open the **COC Quiz Bank** (`teacher/coc_quiz_bank.php`): the 139 game quizzes grouped COC 1 / 2 / 3 / 4 / General, then per mission, with propose-edit / propose-add / disable waiting for admin approval.
  - Keep their own class quizzes as a second tab named "Class Quizzes".
  - Remove the empty "Assign to Subject" dropdown (the `subjects` table does not exist).
  - Fix the "+ Add Question" bug that keeps only the last block.
- **"Students" tab (`teacher/students.php`):**
  - **Two buttons at the top:** **Grade 11** and **Grade 12**. Each grade appears once (no "11" next to "Grade 11").
  - **Under a grade:** its sections, then the students of each section (name, student number, section, XP).
  - **Clicking a student opens their record:**
    - Missions played (`exp_logs`): `COC x.y`, Free Build and Random Quest, with the date, time spent and XP.
    - COC quiz results (`quiz_attempts`), grouped per COC and mission through `quiz_questions.associated_quest`, with the score, date and XP.
    - Total XP, and the last time they played.
  - **Only teachers and the admin** can open these pages.
- **"My Proposals":** keep as it is.
- **`teacher/schedules.php`:** leave it undeployed. Do not link it.

## 7. Admin pages

- **`admin/users.php`:** three tabs replace "Advisers / Subject Teachers / Students":
  - **ICT Faculty Teachers**
  - **ICT 11 Students**
  - **ICT 12 Students**
- **What the admin can do there:**
  - approve, edit, deactivate or delete accounts;
  - set a student's grade and section (dropdown);
  - reset passwords.
- **Remove the role and department options** `grade7_student` and `grade7`.
- **Section list:** add a page or section where the admin adds, renames and deactivates sections per grade.
- **`admin/quizzes.php`:** remove `grade7_student` from "Target Students" (keep "all" = Grade 11/12).
- **`backend/api_users.php?action=approve`:** admin only (today any teacher can approve any account).
- **Other admin pages:** keep them as they are (nodes, connections, WayFinder, schedules, bank approvals, suggestions, leaderboard).

## 8. Security and the game's XP (from the role map)

- **Lock or remove the unauthenticated `/WayQuest/api/index.php` controllers** (Users, Nodes, Schedules). Tell me which you did and why.
- **Upload the updated `exp_log.php`** to `/public_html/api/` (and keep `/public_html/WayQuest/api/` the same). Then the game's `COC x.y`, `Free Build` and `Random Quest` XP is accepted. Test only with test account 27.

## When you are done, send back

- The files and pages you changed, and the SQL you ran (with the results of each check).
- A sample reply from `GET /api/sections.php`.
- The `/api/register.php` rules as implemented: field names, accepted values, error messages.
- Anything you left out, and why.
