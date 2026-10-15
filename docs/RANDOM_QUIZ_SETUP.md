# Random pop-quiz system

A quiz appears at random intervals during gameplay (the player cannot start or skip it). The
earned points are sent to the website backend. Nothing here needs scene edits: everything is
registered as autoloads in `project.godot` and the overlay is built in code.

## Files

| File | What it is |
|---|---|
| `Scripts/quiz/quiz_scheduler.gd` | Autoload `QuizScheduler`: random countdown, safe-moment check, pauses the game, shows the overlay, resumes the game |
| `Scripts/quiz/quiz_overlay.gd` | The quiz UI (`QuizOverlay`): shuffles the pool, picks questions, scores, shows sync status |
| `Scripts/quiz/quiz_sync_manager.gd` | Autoload `QuizSyncManager`: POSTs the points, retries, queues offline |
| `data/quiz_questions.json` | Question pool (edit/add questions here) |

Autoload order matters and is already set: `Global`, `AuthManager`, `QuizSyncManager`, `QuizScheduler`.

## How the pieces connect

```
QuizScheduler  --(countdown hits 0 on a calm moment)-->  pauses the tree, shows QuizOverlay
QuizOverlay    --(player answers, score computed)----->  QuizSyncManager.submit(result)
QuizSyncManager --(HTTPRequest POST)-------------------> {Global.api_base}/quiz_points.php
QuizSyncManager --sync_succeeded / sync_failed--------->  QuizOverlay shows the status
QuizOverlay    --(player presses Continue)-------------> finished(result) -> QuizScheduler unpauses
```

- **When it triggers:** a random 5 to 10 minutes (`min_interval_seconds`, `max_interval_seconds` on
  the `QuizScheduler` autoload). The timer only runs in gameplay scenes (scenes that have a
  `player_body`, i.e. everything built on `pc_assembly.gd`), only while the game is not paused,
  not during the tutorial, and only for a signed-in player. If a dialogue, popup, pause menu or
  crimping/chair mode is active at that moment, it waits and checks again every 5 seconds.
- **Pausing:** `get_tree().paused = true`; held movement/look/jump actions are released so the
  character doesn't keep running afterwards; the mouse is shown and the previous mouse mode is
  restored when the quiz closes. Esc is swallowed during the quiz.
- **The quiz:** `questions_per_quiz` (default 3) random questions from the pool; the answer order
  of each question is shuffled too. Keys 1-4 also answer. 10 points per correct answer
  (`points_per_correct` in the JSON) plus a 5 point bonus for a perfect score.
- **Saving points:** the overlay waits for the server. On success it shows the new total and
  enables Continue. On failure (no connection, server error) it retries twice, then keeps the
  result in `user://quiz_pending.json`, tells the player the points will sync later, and still
  lets them continue, so the game is never stuck. Queued results are re-sent after the next
  login, the next quiz, 3 seconds after the game starts, or when you call
  `QuizSyncManager.flush_pending()`.

Handy calls: `QuizScheduler.start_quiz()` (test it right now), `QuizScheduler.enabled = false`,
`QuizScheduler.reset_countdown()`.

## Question file format

```json
{
  "points_per_correct": 10,
  "questions": [
    {"id": "hw-001", "category": "Hardware", "question": "Which component is the brain?",
     "choices": ["RAM", "CPU", "PSU", "SSD"], "answer": 1}
  ]
}
```

`answer` is the index of the correct choice. Give each question a unique `id` and (optionally)
its own `points`.

## Backend contract (you need to add this endpoint)

`POST {Global.api_base}/quiz_points.php`, `application/x-www-form-urlencoded`:

| Field | Meaning |
|---|---|
| `token` | the player's session token (also sent as `Authorization: Bearer <token>`) |
| `session_id` | unique id of this quiz attempt, use it to ignore duplicates |
| `points` | points the game calculated |
| `correct`, `total` | correct answers / number of questions |
| `time_seconds` | how long the quiz took |
| `answers` | JSON: `[{"id":"hw-001","chosen":"CPU","correct":true}, ...]` |

Reply JSON: `{"success": true, "new_total_xp": 1234}`, or `{"success": false, "message": "..."}`.
HTTP 401/403 is treated as an expired session (queued, not retried); 5xx and network errors are
retried and queued. If a `session_id` was already saved, reply `{"success": true, "duplicate": true,
"new_total_xp": ...}` so the game removes it from the queue.

Security note: the game calculates `points` on the player's device, which a modified client
could fake. Re-check on the server using the `answers` (keep the same question bank there) and
ignore `points` from the client if you can. Always dedupe on `session_id`.

Minimal PHP sketch (adapt to your database and your existing token lookup):

```php
<?php
// quiz_points.php
header('Content-Type: application/json');
$user = get_user_from_token($_POST['token'] ?? '');          // your existing helper
if (!$user) { http_response_code(401); echo json_encode(['success'=>false,'message'=>'bad token']); exit; }
$sid = $_POST['session_id'] ?? '';
if ($sid === '') { echo json_encode(['success'=>false,'message'=>'missing session_id']); exit; }
if (quiz_session_exists($user['id'], $sid)) {                // dedupe
    echo json_encode(['success'=>true,'duplicate'=>true,'new_total_xp'=>$user['xp_points']]); exit;
}
$points = score_answers($_POST['answers'] ?? '[]');          // recompute from your own question bank
add_xp($user['id'], $points);
save_quiz_session($user['id'], $sid, $points);
echo json_encode(['success'=>true,'new_total_xp'=>get_xp($user['id'])]);
```

To use another route, change `ENDPOINT_PATH` at the top of `quiz_sync_manager.gd`.
