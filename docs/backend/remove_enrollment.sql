-- ====================================================================
-- WayQuest - Remove Enrollment Cleanup Script
-- Execute this script ONLY AFTER confirming that the website and Godot game
-- are working properly without the enrollment feature.
-- ====================================================================

-- 1. Drop the subject_enrollments table
DROP TABLE IF EXISTS `subject_enrollments`;

-- Optional: If you also want to remove subject_id reference from quizzes in the future:
-- ALTER TABLE `quizzes` DROP FOREIGN KEY `fk_quiz_subject`;
-- ALTER TABLE `quizzes` DROP COLUMN `subject_id`;

-- Verification:
SHOW TABLES LIKE 'subject_enrollments';
