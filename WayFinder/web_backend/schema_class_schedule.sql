-- Run once on the WayQuest MySQL database (e.g. via phpMyAdmin)

CREATE TABLE IF NOT EXISTS class_packs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    class_code VARCHAR(12) NOT NULL UNIQUE,
    class_name VARCHAR(100) NOT NULL,
    adviser_name VARCHAR(100) DEFAULT '',
    edit_pin_hash VARCHAR(255) DEFAULT NULL,
    is_active TINYINT(1) DEFAULT 1,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS class_pack_items (
    id INT AUTO_INCREMENT PRIMARY KEY,
    pack_id INT NOT NULL,
    building_app_id VARCHAR(20) DEFAULT '',
    building_name VARCHAR(120) NOT NULL,
    room_name VARCHAR(60) NOT NULL DEFAULT '',
    floor_no TINYINT UNSIGNED DEFAULT 0,
    subject_name VARCHAR(120) DEFAULT '',
    teacher_name VARCHAR(100) DEFAULT '',
    days_csv VARCHAR(40) NOT NULL,
    start_hour TINYINT UNSIGNED NOT NULL,
    start_minute TINYINT UNSIGNED NOT NULL,
    FOREIGN KEY (pack_id) REFERENCES class_packs(id) ON DELETE CASCADE,
    INDEX idx_pack (pack_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
