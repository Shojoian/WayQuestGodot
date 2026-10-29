<?php
// EXAMPLE endpoint for the in-game "Feedback & suggestions" box (Settings).
// Copy next to login.php / quiz_submit.php and adapt the two marked lines to your own helpers.
//
//   POST  token, category, message, platform, app_version        (form fields)
//   reply {"success": true}  or  {"success": false, "message": "..."}
//
// Table (run once):
//   CREATE TABLE feedback (
//     feedback_id INT AUTO_INCREMENT PRIMARY KEY,
//     user_id INT NULL,
//     category VARCHAR(40) NOT NULL,
//     message TEXT NOT NULL,
//     platform VARCHAR(30) NULL,
//     app_version VARCHAR(20) NULL,
//     created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
//   );
header('Content-Type: application/json');
require_once __DIR__ . '/db.php';                       // <- your PDO connection ($pdo), as in the other scripts

$message = trim($_POST['message'] ?? '');
if (strlen($message) < 5 || strlen($message) > 600) {
    echo json_encode(['success' => false, 'message' => 'Message must be 5 to 600 characters.']);
    exit;
}
$category = substr($_POST['category'] ?? 'Other', 0, 40);
$platform = substr($_POST['platform'] ?? '', 0, 30);
$version  = substr($_POST['app_version'] ?? '', 0, 20);

// Optional: tie the message to the signed-in user (same token lookup quiz_submit.php uses).
$user_id = null;
$token = $_POST['token'] ?? '';
if ($token !== '') {
    $stmt = $pdo->prepare('SELECT user_id FROM sessions WHERE token = ? LIMIT 1');   // <- adapt to your session table
    $stmt->execute([$token]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);
    $user_id = $row ? (int)$row['user_id'] : null;
}

$stmt = $pdo->prepare('INSERT INTO feedback (user_id, category, message, platform, app_version) VALUES (?, ?, ?, ?, ?)');
$stmt->execute([$user_id, $category, $message, $platform, $version]);
echo json_encode(['success' => true]);
