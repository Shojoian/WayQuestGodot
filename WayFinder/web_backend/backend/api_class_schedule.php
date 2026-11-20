<?php
/**
 * api_class_schedule.php
 * Upload to: https://wayquest.site/backend/api_class_schedule.php
 *
 * Endpoints:
 *   GET  ?action=fetch&code=7K4M9P   -> Fetch class pack & items for students/teachers
 *   POST ?action=save                -> Create or update a class pack & its items
 *   POST ?action=delete              -> Deactivate/delete a class pack (PIN-checked if set)
 */

header("Content-Type: application/json; charset=utf-8");
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET, POST, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type");

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// ── Load DB config (supports both /backend/ and root layouts) ───────────────
$config_paths = [
    __DIR__ . "/config.php",
    __DIR__ . "/../config.php",
    __DIR__ . "/CRIMS/config.php",
    __DIR__ . "/../CRIMS/config.php",
    __DIR__ . "/db.php",
    __DIR__ . "/../db.php",
    __DIR__ . "/CRIMS/db.php",
    __DIR__ . "/../CRIMS/db.php",
];
foreach ($config_paths as $p) {
    if (file_exists($p)) {
        require_once $p;
        break;
    }
}

function json_out(array $data, int $status = 200): void {
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

function generate_code(int $len = 6): string {
    $chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // Excludes O, 0, I, 1, L
    $out = "";
    $max = strlen($chars) - 1;
    for ($i = 0; $i < $len; $i++) {
        $out .= $chars[random_int(0, $max)];
    }
    return $out;
}

function normalize_days($days_in): string {
    $valid = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
    $arr = is_array($days_in) ? $days_in : explode(",", strval($days_in));
    $clean = [];
    foreach ($valid as $d) {
        if (in_array($d, $arr, true)) {
            $clean[] = $d;
        }
    }
    if (empty($clean)) {
        $clean = ["Mon", "Tue", "Wed", "Thu", "Fri"];
    }
    return implode(",", $clean);
}

// ── DB abstraction (PDO or MySQLi) ───────────────────────────────────────────
function db_fetch_pack(string $code): ?array {
    global $pdo, $conn;
    $sql = "SELECT id, class_code, class_name, adviser_name, edit_pin_hash, updated_at
            FROM class_packs WHERE class_code = ? AND is_active = 1 LIMIT 1";
    if (isset($pdo)) {
        $st = $pdo->prepare($sql);
        $st->execute([$code]);
        $row = $st->fetch(PDO::FETCH_ASSOC);
        return $row ?: null;
    }
    if (isset($conn)) {
        $st = $conn->prepare($sql);
        $st->bind_param("s", $code);
        $st->execute();
        $res = $st->get_result();
        $row = $res ? $res->fetch_assoc() : null;
        return $row ?: null;
    }
    return null;
}

function db_fetch_items(int $pack_id): array {
    global $pdo, $conn;
    $sql = "SELECT building_app_id, building_name, room_name, floor_no,
                   subject_name, teacher_name, days_csv, start_hour, start_minute
            FROM class_pack_items
            WHERE pack_id = ?
            ORDER BY start_hour ASC, start_minute ASC, id ASC";
    if (isset($pdo)) {
        $st = $pdo->prepare($sql);
        $st->execute([$pack_id]);
        return $st->fetchAll(PDO::FETCH_ASSOC);
    }
    if (isset($conn)) {
        $st = $conn->prepare($sql);
        $st->bind_param("i", $pack_id);
        $st->execute();
        $res = $st->get_result();
        $rows = [];
        while ($res && ($r = $res->fetch_assoc())) {
            $rows[] = $r;
        }
        return $rows;
    }
    return [];
}

function ensure_tables(): void {
    global $pdo, $conn;
    $sql1 = "CREATE TABLE IF NOT EXISTS class_packs (
        id INT AUTO_INCREMENT PRIMARY KEY,
        class_code VARCHAR(12) NOT NULL UNIQUE,
        class_name VARCHAR(100) NOT NULL,
        adviser_name VARCHAR(100) DEFAULT '',
        edit_pin_hash VARCHAR(255) DEFAULT NULL,
        is_active TINYINT(1) DEFAULT 1,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";
    $sql2 = "CREATE TABLE IF NOT EXISTS class_pack_items (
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
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";
    if (isset($pdo)) {
        $pdo->exec($sql1);
        $pdo->exec($sql2);
    } elseif (isset($conn)) {
        $conn->query($sql1);
        $conn->query($sql2);
    }
}

$action = $_GET['action'] ?? '';
ensure_tables();

if ($action === 'list') {
    try {
        $rows = [];
        $sql = "SELECT p.class_code, p.class_name, p.adviser_name, p.updated_at, COUNT(i.id) AS item_count
                FROM class_packs p
                LEFT JOIN class_pack_items i ON i.pack_id = p.id
                WHERE p.is_active = 1
                GROUP BY p.id
                ORDER BY p.updated_at DESC
                LIMIT 50";
        if (isset($pdo)) {
            $rows = $pdo->query($sql)->fetchAll(PDO::FETCH_ASSOC);
        } elseif (isset($conn)) {
            $res = $conn->query($sql);
            while ($res && ($r = $res->fetch_assoc())) {
                $rows[] = $r;
            }
        }
        json_out(["ok" => true, "packs" => $rows]);
    } catch (Throwable $e) {
        json_out(["ok" => false, "error" => "Could not list class packs."], 500);
    }
}

if ($action === 'fetch') {
    $code = strtoupper(trim(strval($_GET['code'] ?? '')));
    if ($code === '') {
        json_out(["ok" => false, "error" => "Please enter a class code."], 400);
    }
    try {
        $pack = db_fetch_pack($code);
        if (!$pack) {
            json_out(["ok" => false, "error" => "Class code not found."], 404);
        }
        $raw_items = db_fetch_items(intval($pack['id']));
        $items = [];
        foreach ($raw_items as $r) {
            $items[] = [
                "building_app_id" => strval($r['building_app_id'] ?? ''),
                "building_name"   => strval($r['building_name'] ?? ''),
                "room"            => strval($r['room_name'] ?? ''),
                "floor"           => intval($r['floor_no'] ?? 0),
                "subject"         => strval($r['subject_name'] ?? ''),
                "teacher"         => strval($r['teacher_name'] ?? ''),
                "days"            => array_values(array_filter(explode(",", strval($r['days_csv'] ?? '')))),
                "hour"            => intval($r['start_hour'] ?? 8),
                "minute"          => intval($r['start_minute'] ?? 0),
            ];
        }
        json_out([
            "ok" => true,
            "pack" => [
                "code"         => $pack['class_code'],
                "class_name"   => $pack['class_name'],
                "adviser_name" => $pack['adviser_name'],
                "has_pin"      => !empty($pack['edit_pin_hash']),
                "updated_at"   => $pack['updated_at'],
            ],
            "items" => $items,
        ]);
    } catch (Throwable $e) {
        json_out(["ok" => false, "error" => "Server error fetching schedule."], 500);
    }
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_out(["ok" => false, "error" => "Unsupported action or method."], 405);
}

$in = json_decode(file_get_contents("php://input"), true);
if (!is_array($in)) {
    json_out(["ok" => false, "error" => "Invalid JSON body."], 400);
}

if ($action === 'save') {
    $code       = strtoupper(trim(strval($in['code'] ?? '')));
    $class_name = trim(strval($in['class_name'] ?? ''));
    $adviser    = trim(strval($in['adviser_name'] ?? ''));
    $pin        = trim(strval($in['edit_pin'] ?? ''));
    $items_in   = $in['items'] ?? [];

    if ($class_name === '') {
        json_out(["ok" => false, "error" => "Class / Section name is required."], 400);
    }
    if (!is_array($items_in) || count($items_in) === 0) {
        json_out(["ok" => false, "error" => "Add at least one class period."], 400);
    }

    $clean_items = [];
    foreach ($items_in as $it) {
        if (!is_array($it)) continue;
        $bld_name = trim(strval($it['building_name'] ?? ''));
        if ($bld_name === '') continue;
        $clean_items[] = [
            "building_app_id" => substr(trim(strval($it['building_app_id'] ?? '')), 0, 20),
            "building_name"   => substr($bld_name, 0, 120),
            "room_name"       => substr(trim(strval($it['room'] ?? '')), 0, 60),
            "floor_no"        => max(0, min(99, intval($it['floor'] ?? 0))),
            "subject_name"    => substr(trim(strval($it['subject'] ?? '')), 0, 120),
            "teacher_name"    => substr(trim(strval($it['teacher'] ?? '')), 0, 100),
            "days_csv"        => normalize_days($it['days'] ?? []),
            "start_hour"      => max(0, min(23, intval($it['hour'] ?? 8))),
            "start_minute"    => max(0, min(59, intval($it['minute'] ?? 0))),
        ];
    }
    if (empty($clean_items)) {
        json_out(["ok" => false, "error" => "Each class period needs a building."], 400);
    }

    try {
        $existing = ($code !== '') ? db_fetch_pack($code) : null;
        if ($existing) {
            if (!empty($existing['edit_pin_hash']) && !password_verify($pin, $existing['edit_pin_hash'])) {
                json_out(["ok" => false, "error" => "Incorrect Edit PIN for this class code."], 403);
            }
            $pack_id = intval($existing['id']);
            $new_pin_hash = ($pin !== '' && empty($existing['edit_pin_hash']))
                ? password_hash($pin, PASSWORD_DEFAULT)
                : $existing['edit_pin_hash'];

            if (isset($pdo)) {
                $pdo->beginTransaction();
                $pdo->prepare("UPDATE class_packs SET class_name = ?, adviser_name = ?, edit_pin_hash = ? WHERE id = ?")
                    ->execute([$class_name, $adviser, $new_pin_hash, $pack_id]);
                $pdo->prepare("DELETE FROM class_pack_items WHERE pack_id = ?")->execute([$pack_id]);
                $ins = $pdo->prepare("INSERT INTO class_pack_items
                    (pack_id, building_app_id, building_name, room_name, floor_no, subject_name, teacher_name, days_csv, start_hour, start_minute)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
                foreach ($clean_items as $ci) {
                    $ins->execute([
                        $pack_id, $ci['building_app_id'], $ci['building_name'], $ci['room_name'],
                        $ci['floor_no'], $ci['subject_name'], $ci['teacher_name'], $ci['days_csv'],
                        $ci['start_hour'], $ci['start_minute']
                    ]);
                }
                $pdo->commit();
            } elseif (isset($conn)) {
                $conn->begin_transaction();
                $st = $conn->prepare("UPDATE class_packs SET class_name = ?, adviser_name = ?, edit_pin_hash = ? WHERE id = ?");
                $st->bind_param("sssi", $class_name, $adviser, $new_pin_hash, $pack_id);
                $st->execute();
                $del = $conn->prepare("DELETE FROM class_pack_items WHERE pack_id = ?");
                $del->bind_param("i", $pack_id);
                $del->execute();
                $ins = $conn->prepare("INSERT INTO class_pack_items
                    (pack_id, building_app_id, building_name, room_name, floor_no, subject_name, teacher_name, days_csv, start_hour, start_minute)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
                foreach ($clean_items as $ci) {
                    $ins->bind_param("isssisssii",
                        $pack_id, $ci['building_app_id'], $ci['building_name'], $ci['room_name'],
                        $ci['floor_no'], $ci['subject_name'], $ci['teacher_name'], $ci['days_csv'],
                        $ci['start_hour'], $ci['start_minute']
                    );
                    $ins->execute();
                }
                $conn->commit();
            }
            json_out(["ok" => true, "code" => $code, "updated" => true]);
        }

        // Create new class pack with unique 6-char code
        $new_code = "";
        for ($try = 0; $try < 12; $try++) {
            $cand = generate_code(6);
            if (!db_fetch_pack($cand)) {
                $new_code = $cand;
                break;
            }
        }
        if ($new_code === "") {
            json_out(["ok" => false, "error" => "Could not allocate a unique code. Try again."], 500);
        }
        $pin_hash = ($pin !== '') ? password_hash($pin, PASSWORD_DEFAULT) : null;

        if (isset($pdo)) {
            $pdo->beginTransaction();
            $st = $pdo->prepare("INSERT INTO class_packs (class_code, class_name, adviser_name, edit_pin_hash) VALUES (?, ?, ?, ?)");
            $st->execute([$new_code, $class_name, $adviser, $pin_hash]);
            $pack_id = intval($pdo->lastInsertId());
            $ins = $pdo->prepare("INSERT INTO class_pack_items
                (pack_id, building_app_id, building_name, room_name, floor_no, subject_name, teacher_name, days_csv, start_hour, start_minute)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
            foreach ($clean_items as $ci) {
                $ins->execute([
                    $pack_id, $ci['building_app_id'], $ci['building_name'], $ci['room_name'],
                    $ci['floor_no'], $ci['subject_name'], $ci['teacher_name'], $ci['days_csv'],
                    $ci['start_hour'], $ci['start_minute']
                ]);
            }
            $pdo->commit();
        } elseif (isset($conn)) {
            $conn->begin_transaction();
            $st = $conn->prepare("INSERT INTO class_packs (class_code, class_name, adviser_name, edit_pin_hash) VALUES (?, ?, ?, ?)");
            $st->bind_param("ssss", $new_code, $class_name, $adviser, $pin_hash);
            $st->execute();
            $pack_id = intval($conn->insert_id);
            $ins = $conn->prepare("INSERT INTO class_pack_items
                (pack_id, building_app_id, building_name, room_name, floor_no, subject_name, teacher_name, days_csv, start_hour, start_minute)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
            foreach ($clean_items as $ci) {
                $ins->bind_param("isssisssii",
                    $pack_id, $ci['building_app_id'], $ci['building_name'], $ci['room_name'],
                    $ci['floor_no'], $ci['subject_name'], $ci['teacher_name'], $ci['days_csv'],
                    $ci['start_hour'], $ci['start_minute']
                );
                $ins->execute();
            }
            $conn->commit();
        }
        json_out(["ok" => true, "code" => $new_code, "updated" => false]);
    } catch (Throwable $e) {
        if (isset($pdo) && $pdo->inTransaction()) $pdo->rollBack();
        json_out(["ok" => false, "error" => "Database error saving schedule."], 500);
    }
}

json_out(["ok" => false, "error" => "Unknown action."], 400);
