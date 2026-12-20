# Backend update guide: Random Quest XP and COC tags

For whoever manages the WayQuest website and database (PHP + MySQL on Hostinger).

**In short:** run one small SQL script on the live database, then check that repeated jobs pay XP every time. No PHP file
should need changing. About 15 minutes.

## What is changing and why

In the game, Random Quest jobs were changed in two ways. The database must match, because **the server decides the XP**
(`quiz_questions.xp_reward`), not the game.

1. **More XP for five jobs.** The student now does the repair for real (removes RAM, cleans dust, crimps a cable and so on),
   so these jobs pay more.
2. **Correct COC tag for six jobs.** They were filed under the wrong competency.

| `question_id` | `quiz_id` | Job | COC tag | XP |
|---|---|---|---|---|
| 903003 | 900303 | Beeps and no display | COC 1.3 (same) | 12 → **30** |
| 903006 | 900306 | Cable will not link | COC 2.1 (same) | 14 → **50** |
| 903018 | 900318 | Dusty overheating PC | COC 4.4 (same) | 14 → **30** |
| 903021 | 900321 | Router frozen | COC 4.5 (same) | 12 → **20** |
| 903024 | 900324 | CPU throttling under load | COC 1.3 → **COC 1.1** | 14 (same) |
| 903025 | 900325 | Dual-channel RAM not activating | COC 1.4 → **COC 1.1** | 12 → **30** |
| 903026 | 900326 | No internet: Default Gateway Unreachable | COC 2.1 → **COC 2.4** | 12 (same) |
| 903027 | 900327 | Switch network loop (Broadcast Storm) | COC 3.1 → **COC 4.5** | 15 (same) |
| 903028 | 900328 | Electrostatic safety precautions | COC 4.1 → **COC 4.4** | 11 (same) |
| 903029 | 900329 | No display signal after GPU upgrade | COC 4.3 → **COC 1.1** | 13 (same) |

No question text, choices or correct answers change. Past attempts and XP already earned stay as they are.

**When:** any time, it is not urgent. Until it is done, the game sends
each of the five jobs 2 to 4 times to reach about the same XP, so `exp_logs` and `quiz_attempts` show 2 to 4 rows for one job.
After the update the game sees the new XP in the reply and sends each job once. No new game version is needed for that.

## Do not

- **Do not import `seed_quiz_bank.sql` again** if the jobs are already in the database. It would put the game's text back
  over question edits that teachers made and the admin approved.
- **Do not add a limit on repeating Random Quest jobs.** Students are meant to farm points in that mode.

## Step 1: Back up

In phpMyAdmin, open the WayQuest database, then Export → Quick → SQL. Keep the file until everything is checked.

## Step 2: Check that the jobs are there

```sql
SELECT COUNT(*) AS jobs FROM quiz_questions WHERE question_id BETWEEN 903000 AND 903029;
```

- **30:** continue with step 3.
- **0:** the seed was never imported. Import the current `seed_quiz_bank.sql` once. It already has the new values, so skip
  step 3 and go to step 4.
- **Anything else:** stop and tell the game developer.

## Step 3: Run the update

Paste this in phpMyAdmin → SQL. It is the same as the file `update_random_quests.sql`.

```sql
-- COC tags
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903024 AND associated_quest = 'COC 1.3';
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903025 AND associated_quest = 'COC 1.4';
UPDATE quiz_questions SET associated_quest = 'COC 2.4' WHERE question_id = 903026 AND associated_quest = 'COC 2.1';
UPDATE quiz_questions SET associated_quest = 'COC 4.5' WHERE question_id = 903027 AND associated_quest = 'COC 3.1';
UPDATE quiz_questions SET associated_quest = 'COC 4.4' WHERE question_id = 903028 AND associated_quest = 'COC 4.1';
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903029 AND associated_quest = 'COC 4.3';

-- XP of the real repairs
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903003 AND xp_reward = 12;
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903025 AND xp_reward = 12;
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903018 AND xp_reward = 14;
UPDATE quiz_questions SET xp_reward = 50 WHERE question_id = 903006 AND xp_reward = 14;
UPDATE quiz_questions SET xp_reward = 20 WHERE question_id = 903021 AND xp_reward = 12;
```

Each line should report **1 row affected**. It is safe to run again: the second time every line reports 0 rows.
If a line reports 0 rows the first time, that value was already changed by someone. Step 4 shows what it is now.

## Step 4: Check the result

```sql
SELECT question_id, quiz_id, associated_quest, xp_reward
FROM quiz_questions
WHERE question_id IN (903003,903006,903018,903021,903024,903025,903026,903027,903028,903029)
ORDER BY question_id;
```

Expected:

| question_id | quiz_id | associated_quest | xp_reward |
|---|---|---|---|
| 903003 | 900303 | COC 1.3 | 30 |
| 903006 | 900306 | COC 2.1 | 50 |
| 903018 | 900318 | COC 4.4 | 30 |
| 903021 | 900321 | COC 4.5 | 20 |
| 903024 | 900324 | COC 1.1 | 14 |
| 903025 | 900325 | COC 1.1 | 30 |
| 903026 | 900326 | COC 2.4 | 12 |
| 903027 | 900327 | COC 4.5 | 15 |
| 903028 | 900328 | COC 4.4 | 11 |
| 903029 | 900329 | COC 1.1 | 13 |

If a row is different, ask the game developer before changing it by hand.

## Step 5: Make sure repeated jobs pay XP every time

A student may do the same Random Quest job many times, and **every right answer must pay**. The copy of `quiz_submit.php`
in `wayquest_no_enrollment_patch.zip` (8 November 2026) already does this: it adds `xp_reward` for each right answer and never
looks at earlier attempts. Please confirm that the live one still works that way.

**5a. Open the live `/public_html/api/quiz_submit.php`** (the folder the game calls; `/public_html/WayQuest/api/` should be the
same file).

- It should **not** read `quiz_attempts` before paying the XP (for example "already attempted" or "only the first attempt pays").
- If it does, skip that rule for Random Quest jobs only, which are `quiz_id` **900300 to 900329**. Leave the rule on for every
  other quiz.

**5b. Check the table keys:**

```sql
SHOW INDEX FROM quiz_attempts WHERE Non_unique = 0;
```

Only the `PRIMARY` key should be listed. A unique key on the student and quiz together (`user_id` + `quiz_id`) is a problem:
the XP is paid first, then saving the attempt fails, the game gets an error and sends the same job again, and the XP is paid
more than once. If there is such a key, tell the game developer before removing it.

## Step 6: Test with a student account

Use a **test account** with `role = 'seniorhigh_student'`, because the test adds XP to it. Teachers and admins do not earn XP.

**6a. The same job twice, straight to the server.** (The game hands out all 30 jobs before one repeats, so this is quicker than
playing.) Put the token that `login.php` returns for the test account in place of `YOUR_TOKEN` and send this **two times**, as one
line in a terminal, or with the same fields in Postman:

```
curl -X POST https://wayquest.site/api/quiz_submit.php -d "token=YOUR_TOKEN" -d "quiz_id=900321" -d "time_seconds=30" --data-urlencode "answers={\"903021\":\"A\"}"
```

Both replies should have `"success":true`, `"score":1` and **`"exp_earned":20`**, and `new_total_xp` should go up by 20 each time.

**6b. Check what was saved:**

```sql
SELECT quest_type, exp_earned FROM exp_logs WHERE user_id = <id> AND quest_type = '[Bank] Job: Router frozen';

SELECT quiz_id, score, total_questions, exp_earned FROM quiz_attempts WHERE user_id = <id> AND quiz_id = 900321;
```

Each should show **two rows of 20 XP** (more if the account did this job before).

**6c. With the game developer:** sign in to the new game version, open Random Quests and finish one job from the table, answering
right the first time. The profile should show the new points after syncing.

Normal, not a mistake:
- A job answered wrong first adds a row to `quiz_attempts` with score 0 and 0 XP, and no row to `exp_logs`.
- The crimping job also logs *RJ45 Crimping* through `exp_log.php`, once per visit. That is separate from the 50 XP and was
  already there.

To take the test XP off again, lower `users.xp_points` of the test account by 40 and delete its rows found in 6b.

## Undo

Run this to go back to the old values, or restore the backup from step 1.

```sql
UPDATE quiz_questions SET associated_quest = 'COC 1.3' WHERE question_id = 903024;
UPDATE quiz_questions SET associated_quest = 'COC 1.4' WHERE question_id = 903025;
UPDATE quiz_questions SET associated_quest = 'COC 2.1' WHERE question_id = 903026;
UPDATE quiz_questions SET associated_quest = 'COC 3.1' WHERE question_id = 903027;
UPDATE quiz_questions SET associated_quest = 'COC 4.1' WHERE question_id = 903028;
UPDATE quiz_questions SET associated_quest = 'COC 4.3' WHERE question_id = 903029;

UPDATE quiz_questions SET xp_reward = 12 WHERE question_id IN (903003, 903021, 903025);
UPDATE quiz_questions SET xp_reward = 14 WHERE question_id IN (903006, 903018);
```

## When you are done, send back

- The result table of step 4.
- Whether the live `quiz_submit.php` pays repeated jobs (step 5a), and any unique keys found in step 5b.
- The two replies from step 6a and the rows from 6b.
