<?php
/**
 * get_schedule.php
 * Place this file in the SAME directory as api.php on the server root.
 *
 * Returns schedule entries for a given node as JSON.
 * Query param: node_id (int)
 *
 * Actual WayQuest DB schema (schedules table):
 *   id, node_id, day_of_week, time_range, grade_level, section_name, subject_name, teacher_name
 */

header("Content-Type: application/json");
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET");

// ── Load DB config (same one api.php uses) ───────────────────────────────────
$config_paths = [
    __DIR__ . "/config.php",
    __DIR__ . "/CRIMS/config.php",
    __DIR__ . "/db.php",
    __DIR__ . "/CRIMS/db.php",
];
foreach ($config_paths as $p) {
    if (file_exists($p)) {
        require_once $p;
        break;
    }
}

// ── Validate input ────────────────────────────────────────────────────────────
$node_id = isset($_GET['node_id']) ? intval($_GET['node_id']) : 0;
if ($node_id <= 0) {
    echo json_encode([]);
    exit;
}

// ── Query using actual column names from WayQuest DB ─────────────────────────
$sql = "
    SELECT
        day_of_week,
        time_range,
        grade_level,
        section_name,
        subject_name,
        teacher_name
    FROM schedules
    WHERE node_id = ?
    ORDER BY FIELD(day_of_week,
        'Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'
    )
";

try {
    $rows = [];

    // PDO path
    if (isset($pdo)) {
        $stmt = $pdo->prepare($sql);
        $stmt->execute([$node_id]);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

    // MySQLi path
    } elseif (isset($conn)) {
        $stmt = $conn->prepare(str_replace('?', '?', $sql));
        $stmt->bind_param("i", $node_id);
        $stmt->execute();
        $result = $stmt->get_result();
        while ($row = $result->fetch_assoc()) {
            $rows[] = $row;
        }

    } else {
        echo json_encode([]);
        exit;
    }

    echo json_encode(array_values($rows));

} catch (Exception $e) {
    echo json_encode([]);
}
