<?php

// Salva le sessioni nel database, così tutte le repliche le vedono.
require_once __DIR__ . '/database.php';

class SessioniDB implements SessionHandlerInterface
{
    public function __construct(private PDO $pdo) {}

    public function open(string $path, string $name): bool { return true; }

    public function close(): bool { return true; }

    public function read(string $id): string|false
    {
        $q = $this->pdo->prepare('SELECT data FROM sessions WHERE id = ?');
        $q->execute([$id]);
        $data = $q->fetchColumn();
        return $data === false ? '' : $data;
    }

    public function write(string $id, string $data): bool
    {
        // Le sessioni vuote (es. i controlli di salute) non si salvano.
        if ($data === '') {
            return $this->destroy($id);
        }
        $q = $this->pdo->prepare('REPLACE INTO sessions (id, data, updated_at) VALUES (?, ?, NOW())');
        return $q->execute([$id, $data]);
    }

    public function destroy(string $id): bool
    {
        $q = $this->pdo->prepare('DELETE FROM sessions WHERE id = ?');
        return $q->execute([$id]);
    }

    // Cancella le sessioni scadute.
    public function gc(int $max_lifetime): int|false
    {
        $q = $this->pdo->prepare('DELETE FROM sessions WHERE updated_at < NOW() - INTERVAL ? SECOND');
        $q->bindValue(1, $max_lifetime, PDO::PARAM_INT);
        $q->execute();
        return $q->rowCount();
    }
}

session_set_save_handler(new SessioniDB($pdo), true);
session_start();