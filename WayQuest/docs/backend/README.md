# Backend setup for quiz and job points

## Why points were not syncing
The game sent pop-quiz results to `POST /api/quiz_points.php`. That endpoint was never part of the
backend, and the database has no table for random quizzes, so every request failed and the result
stayed in the offline queue (the dev machine had over a hundred waiting).

## What it does now
Quiz Bank quizzes and Random Quest jobs are sent to the backend's **existing** grading endpoint,
`POST /api/quiz_submit.php`, exactly like the class quizzes:

| Field | Value |
|---|---|
| `token` | session token from login |
| `quiz_id` | a row in `quizzes` |
| `answers` | JSON `{"<question_id>": "A".."D"}` |
| `time_seconds` | duration |

The server grades by `quiz_questions.correct_choice`, writes `quiz_attempts` and `exp_logs`, adds the
XP to `users.xp_points`, and answers `{success, score, total, exp_earned, new_total_xp}`. The game
shows those numbers, stores them in the profile history and updates the player's XP.

## Activity XP
PC Assembly, RJ45 Crimping, OS Installation and quest results go to the existing `exp_log.php`
(`token`, `quest_type`, `time_seconds`) through the same offline queue, so they are retried too.
An expired session never drops anything: the queue waits for the next sign-in. Only a result the
server itself rejects five times is dropped.

## One step for you: import the bank
The questions have to exist in the database so the server can grade them:

```
mysql -h <host> -u <user> -p WayQuest < docs/backend/seed_quiz_bank.sql
```

It adds the 139 bank questions as one-question quizzes (`quiz_id` 900400 to 900538, titles start with `[Bank]`), 30 one-question job quizzes
(900300 to 900329) and their 130 questions (ids 904000+ and 903000+). It is safe to run again. The ids start at 900000 so they never collide with, or overwrite, quizzes that teachers create on the website (teacher-made quizzes keep working exactly as before; the game lists them in the class quiz screen and submits them through `quiz_submit.php`). If you imported an earlier version of this file (ids 100-125 and 300-323), those old `[Bank]` rows are unused now. Every bank
quiz belongs to the first admin account (`SET @admin` at the top of the file). Import it once, before teachers
edit questions on the website: running it again puts the game's text back over approved teacher edits. The game hides `[Bank]` quizzes from the class quiz list. If your teacher web page lists every
quiz, filter titles that start with `[Bank]` there too.

After editing `data/quiz_questions.json` or `data/random_quests.json` (add new entries at the END of
the file), regenerate the SQL and import it. No Python needed, the Godot exe does it:

```
Godot.exe --headless --path . --script res://tools/gen_quiz_seed.gd --log-file gen_seed.log
```

`gen_seed.log` says `WROTE ...` on success. If it lists `FIX` lines instead, copy those `quiz_id` /
`db_id` values into the new entries and run it again. (`tools/gen_quiz_seed.py` does the same with Python.)

### Adding questions or jobs without touching the server
The server only grades questions it has rows for. A new question or job can skip the import: give it
`"grade_as": "<id of an existing one in the same COC>"`. The game then sends that existing
question's ids, with its right letter when the player is right and a wrong letter otherwise, so the
XP and score on the account are correct; the server's own log shows the stand-in's title. No job uses
it right now; a new COC 2.1 job could have `"grade_as": "rq-21-a"`.

Other edits that need no server change: shuffling and random order (the game always sends the
letter of the original JSON order), and rewording question or choice text. Only moving which choice
is correct for a question the server has (or adding one without `grade_as`) needs a new import.
A changed `coc` tag counts in the game at once, but the website groups by the server's copy: update that too
(`update_random_quests.sql` does it for the six Random Quest jobs that were moved to the right COC). The same goes for a
job's `points`: the server pays its own `xp_reward`, so that file also raises the XP of the five real repairs. Until it has
been run, the game sends those five jobs 2 to 4 times to reach about the same XP, which shows as 2 to 4 rows per job in
`exp_logs` and `quiz_attempts`.
Step-by-step for the backend: `BACKEND_UPDATE_GUIDE.md`.
Activity XP (`exp_log.php`) only accepts its own names: PC Assembly, RJ45 Crimping, OS Installation,
quest 1, quest 2 (and rj45 / assembly / os).

## Checking it
- Finish a bank quiz in the game; the console prints `[QuizSync] quiz_id=... reply: {...}`.
- A reply of `Quiz not found` means the seed was not imported. `Invalid token` means the session expired:
  sign in again and the queued results are sent.
- Results of another account on the same device stay queued until that account signs in.

## Not verified
The backend source is not in this repo, so `quiz_submit.php` was matched to the database dump and to how
the class quizzes already call it, then tested against a local stand-in that grades the same way. If the
real script also requires things like enrollment in a subject, those quizzes need `subject_id` set.
