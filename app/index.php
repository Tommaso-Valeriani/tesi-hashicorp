<?php

require_once __DIR__ . '/../sessions.php';

if (!isset($_SESSION['user_id'])) {
    header('Location: login.php');
    exit;
}

require_once __DIR__ . '/../database.php';

$message = '';
$items = [];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {

    $item = trim($_POST['item']);

    if ($item !== '') {

        $query = $pdo->prepare(
            'INSERT INTO shopping_list (user_id, item)
             VALUES (:user_id, :item)'
        );

        $query->execute([
            'user_id' => $_SESSION['user_id'],
            'item' => $item
        ]);

        $message = 'Elemento inserito correttamente!';
    }
}

if (isset($_GET['action']) && $_GET['action'] === 'list') {

    $query = $pdo->prepare(
        'SELECT item, created_at
         FROM shopping_list
         WHERE user_id = :user_id
         ORDER BY id DESC'
    );

    $query->execute([
        'user_id' => $_SESSION['user_id']
    ]);

    $items = $query->fetchAll();
}

?>

<!DOCTYPE html>
<html lang="it">

<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Lista della spesa</title>
</head>

<body>

    <h1>Lista della spesa</h1>

    <p>
        Benvenuto,
        <?php echo htmlspecialchars($_SESSION['user_email']); ?>!
    </p>

    <h2>Inserisci un elemento</h2>

    <form method="POST" action="index.php">

        <input
            type="text"
            name="item"
            placeholder="Nome elemento"
            required
        >

        <button type="submit">
            Inserisci nel database
        </button>

    </form>

    <?php if ($message !== ''): ?>
        <p><?php echo htmlspecialchars($message); ?></p>
    <?php endif; ?>

    <h2>Visualizza la lista</h2>

    <form method="GET" action="index.php">

        <button type="submit" name="action" value="list">
            Leggi dal database
        </button>

    </form>

    <?php if (isset($_GET['action']) && $_GET['action'] === 'list'): ?>

        <h3>Elementi inseriti</h3>

        <?php if (count($items) > 0): ?>

            <ul>
                <?php foreach ($items as $item): ?>
                    <li>
                        <?php echo htmlspecialchars($item['item']); ?>
                        -
                        <?php echo htmlspecialchars($item['created_at']); ?>
                    </li>
                <?php endforeach; ?>
            </ul>

        <?php else: ?>

            <p>Non hai ancora inserito elementi.</p>

        <?php endif; ?>

    <?php endif; ?>

</body>
</html>