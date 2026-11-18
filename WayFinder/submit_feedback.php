<?php
/**
 * submit_feedback.php
 * Place this file in the SAME directory as api.php on the server root.
 *
 * Accepts POST JSON from the Godot FeedbackPanel and stores it.
 * Body: { category, rating (0-5), message, node_id, location, player_name, platform }
 *
 * Create the table once:
 *
 *   CREATE TABLE feedback (
 *       id          INT AUTO_INCREMENT PRIMARY KEY,
 *       category    VARCHAR(50)   NOT NULL,
 *       rating      TINYINT       NOT NULL DEFAULT 0,
 *       message     TEXT          NOT NULL,
 *       node_id     INT           NULL,
 *       location    VARCHAR(255)  NULL,
 *       player_name VARCHAR(100)  NULL,
 *       platform    VARCHAR(50)   NULL,
 *       created_at  TIMESTAMP     DEFAULT CURRENT_TIMESTAMP
 *   );
 */

header("Content-Type: application/json");
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: POST");

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(["ok" => false, "error" => "POST only"]);
    exit;
}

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

// ── Validate input (never trust the client) ──────────────────────────────────
$in = json_decode(file_get_contents("php://input"), true);
if (!is_array($in)) {
    http_response_code(400);
    echo json_encode(["ok" => false, "error" => "Invalid JSON"]);
    exit;
}

$allowed_categories = ["Suggestion", "Wrong map / route info", "Bug / problem", "Other"];
$category    = in_array($in["category"] ?? "", $allowed_categories, true) ? $in["category"] : "Other";
$rating      = max(0, min(5, intval($in["rating"] ?? 0)));
$message     = trim(strval($in["message"] ?? ""));
$node_id     = intval($in["node_id"] ?? -1);
$node_id     = $node_id > 0 ? $node_id : null;
$location    = mb_substr(strval($in["location"] ?? ""), 0, 255);
$player_name = mb_substr(strval($in["player_name"] ?? ""), 0, 100);
$platform    = mb_substr(strval($in["platform"] ?? ""), 0, 50);

if ($message === "" || mb_strlen($message) > 1000) {
    http_response_code(400);
    echo json_encode(["ok" => false, "error" => "Message must be 1-1000 characters"]);
    exit;
}

$sql = "INSERT INTO feedback (category, rating, message, node_id, location, player_name, platform)
        VALUES (?, ?, ?, ?, ?, ?, ?)";
$params = [$category, $rating, $message, $node_id, $location, $player_name, $platform];

try {
    if (isset($pdo)) {
        $pdo->prepare($sql)->execute($params);
    } elseif (isset($conn)) {
        $stmt = $conn->prepare($sql);
        $stmt->bind_param("sisisss", ...$params);
        $stmt->execute();
    } else {
        throw new Exception("No DB connection");
    }
    echo json_encode(["ok" => true]);
} catch (Exception $e) {
    http_response_code(500);
    echo json_encode(["ok" => false, "error" => "Server error"]);
}
