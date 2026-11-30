-- Random Quest jobs: the right COC for six of them, and more XP for the five that are repaired for real.
-- The game's data has the same values. For a database that already has seed_quiz_bank.sql: import this
-- file instead of the whole seed again, which would put the game's text back over approved teacher edits.
-- Changes the COC tag and the XP only: no text or answers. Safe to run again; a value a teacher changed stays.

-- COC tags
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903024 AND associated_quest = 'COC 1.3';   -- CPU throttling under load
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903025 AND associated_quest = 'COC 1.4';   -- Dual-channel RAM not activating
UPDATE quiz_questions SET associated_quest = 'COC 2.4' WHERE question_id = 903026 AND associated_quest = 'COC 2.1';   -- No internet: Default Gateway Unreachable
UPDATE quiz_questions SET associated_quest = 'COC 4.5' WHERE question_id = 903027 AND associated_quest = 'COC 3.1';   -- Switch network loop (Broadcast Storm)
UPDATE quiz_questions SET associated_quest = 'COC 4.4' WHERE question_id = 903028 AND associated_quest = 'COC 4.1';   -- Electrostatic safety precautions
UPDATE quiz_questions SET associated_quest = 'COC 1.1' WHERE question_id = 903029 AND associated_quest = 'COC 4.3';   -- No display signal after GPU upgrade

-- XP of the real repairs
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903003 AND xp_reward = 12;   -- Beeps and no display
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903025 AND xp_reward = 12;   -- Dual-channel RAM not activating
UPDATE quiz_questions SET xp_reward = 30 WHERE question_id = 903018 AND xp_reward = 14;   -- Dusty overheating PC
UPDATE quiz_questions SET xp_reward = 50 WHERE question_id = 903006 AND xp_reward = 14;   -- Cable will not link
UPDATE quiz_questions SET xp_reward = 20 WHERE question_id = 903021 AND xp_reward = 12;   -- Router frozen
