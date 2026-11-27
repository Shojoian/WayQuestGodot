# Task for Antigravity: ICT Faculty dashboard and COC 1–4 quiz bank (website + backend)

You handle the WayQuest website and backend (PHP + MySQL on Hostinger). The Godot game is handled separately:
do not change any file in `D:\Projects\WayQuestGodot` except reading it. Follow your own audit
(`C:\Users\tamay\.gemini\antigravity\brain\450b9fb0-4638-41e9-b22f-6aafbfc086ab\wayquest_quiz_backend_audit.md`).

## Goal

ICT Faculty teachers (Senior High) manage the COC 1–4 post-mission quiz questions on the website.

- There is one shared bank for all senior high students.
- Grade 7 teachers do not see it.
- Every add, edit, disable or enable by a teacher waits for admin approval before students get it.
- The game downloads the approved bank.

## Files you need

| What | Path |
|---|---|
| All 139 bank questions + 30 Random Quest jobs, as SQL | `D:\Projects\WayQuestGodot\WayQuest\docs\backend\seed_quiz_bank.sql` |
| The same questions as the game reads them | `D:\Projects\WayQuestGodot\WayQuest\data\quiz_questions.json` |
| How the seed is made (do not run it) | `D:\Projects\WayQuestGodot\WayQuest\tools\gen_quiz_seed.gd` |
| Backend notes from the game side | `D:\Projects\WayQuestGodot\WayQuest\docs\backend\README.md` |

**About the seed file:**
- **Tested:** it was imported twice into a local MariaDB 10.4 copy of `users`, `quizzes` and `quiz_questions`. Both times it gave 169 quizzes and 169 questions, with no duplicates and every row tagged with its COC.
- **Owner:** `SET @admin := (SELECT user_id FROM users WHERE role = 'admin' ORDER BY user_id LIMIT 1);` makes the first admin the owner (`quizzes.teacher_id`) of every bank quiz.
- **What it contains:**
  - Bank quiz ids 900400–900538, one question each; question ids 904000–904138.
  - Random Quest jobs: quiz ids 900300–900329, question ids 903000–903029.
- **Run it ONCE, and only after the user says yes.** Running it again would put the game's text back over teacher edits that the admin approved.

## 1. Registration

- In `teacher_register.php`, add a required choice "Department" with two options: "Grade 7" or "ICT Faculty".
- Store it in a new column `users.department` (`'grade7'` | `'ict'`).
- Keep `role = 'teacher'`, so login, `verify_token` and `is_approved` keep working. Existing teachers stay `NULL` until the admin sets their department.
- In `admin/users.php`, show and edit the department. The admin still approves teacher accounts as today.

## 2. Database

1. **Check first:** `SELECT COUNT(*) FROM quizzes WHERE quiz_id BETWEEN 900400 AND 900538;`
2. **Ask the user, then import** `seed_quiz_bank.sql` (above) in phpMyAdmin.
3. **Add to `quiz_questions`:**
   - `is_active TINYINT(1) NOT NULL DEFAULT 1`
   - `author_id INT NULL` (references `users.user_id`)
   - `updated_at TIMESTAMP NULL`
4. **Author rule (the user's decision):**
   - All seeded bank questions start with the admin as author: `UPDATE quiz_questions SET author_id = @admin WHERE question_id BETWEEN 904000 AND 904138;`
   - When the admin approves a teacher's **add** or **edit**, `author_id` becomes that teacher.
   - Approving a **disable** or **enable** does not change the author.
5. **Version counter:** add a bank version counter (a small settings row is enough). It goes up by 1 on every approved change, and never on a mere proposal.
6. **Fix `api_quizzes.php`:** it must save `associated_quest`, `xp_reward` and `is_active`.
7. **Never hard-delete bank questions,** and never set `quizzes.is_active = 0` on bank quizzes. Students' offline results still point to them.

## 3. ICT Faculty dashboard (`role = 'teacher' AND department = 'ict'`)

**"COC Quiz Bank" page:**
- Tabs or sections: COC 1, COC 2, COC 3, COC 4, General. Under each COC, list its missions; under each mission, its questions.
- The bank is filled from the start (5 questions each):
  - COC 1.1–1.5
  - COC 2.1–2.4
  - COC 3.1–3.8
  - COC 4.1–4.8
  - General has 14 questions.
  - COC 1.6, 2.5, 3.9 and 4.9 have no questions of their own; their quiz mixes the whole COC. Show that note.
- Each question shows:
  - the question and its 4 choices
  - the correct answer and the points
  - active or disabled
  - its author (name)
  - the last update date

**What teachers can PROPOSE:**
- edit a question
- add a question to a mission
- disable or enable a question

Only 4-choice multiple choice is allowed. A proposal does not change what students see.

**"My proposals" page:** each proposal with its status (Pending / Approved / Rejected) and the admin's note.

Grade 7 teachers and students cannot open these pages.

## 4. Admin approval (admin dashboard)

**New table `quiz_bank_changes`:**

| Column | Notes |
|---|---|
| `change_id` | |
| `action` | `add`, `edit`, `disable` or `enable` |
| `question_id` | `NULL` for an add |
| `coc` | e.g. `'COC 1.1'` |
| proposed question, `choice_a`–`choice_d`, `correct_choice`, `points` | |
| `proposed_by`, `proposed_at` | |
| `status` | `pending`, `approved` or `rejected` |
| `reviewed_by`, `reviewed_at`, `admin_note` | |

**Admin page "Quiz Bank Approvals":**
- Lists the pending changes, with BEFORE and AFTER shown side by side.
- The admin can Approve, or Reject with a note.

**What Approve does, in one transaction:**
1. Apply the change to `quiz_questions`.
2. Set `author_id` (add or edit only) and `updated_at`.
3. Raise the bank version.

A new question gets its own quiz titled `[Bank] Qnnn COC x.y`, with `quiz_id` and `question_id` taken above the highest existing bank ids. Never put it under a `[Bank] Job:` quiz.

## 5. API for the game (deploy in `/public_html/api/`, the live API folder)

```
GET /api/coc_quiz_bank.php?token=...      (also accept Authorization: Bearer; reuse verify_token)
-> {"success": true, "version": 7, "questions": [
     {"question_id": 904000, "quiz_id": 900400, "coc": "COC 1.1", "question": "...",
      "choices": ["A text", "B text", "C text", "D text"], "answer": "C", "points": 10, "active": true}
   ]}
```

- **What it returns:**
  - Approved content only.
  - All `[Bank]` questions except `[Bank] Job:`.
  - Disabled questions too, with `"active": false`.
- **Grading:** `quiz_submit.php` keeps grading these ids exactly as now, including disabled questions. Also update the live copy in `/public_html/api/`.
- **Bad token:** an invalid token returns HTTP 401 with `{"success": false}`.

## When you are done, send back

- What you changed (files and pages).
- The SQL you ran, and the result of the count check from section 2.
- A sample JSON reply from `coc_quiz_bank.php`.
