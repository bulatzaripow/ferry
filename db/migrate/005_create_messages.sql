-- Archive of every message received from both messengers, kept for 30 days.
-- Files are not stored: payload only has the references that came with the message.
CREATE TABLE messages (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  source     TEXT    NOT NULL CHECK (source IN ('max', 'telegram')),
  chat_id    INTEGER,
  message_id TEXT,
  author     TEXT,
  text       TEXT,
  payload    TEXT    NOT NULL,
  created_at INTEGER NOT NULL,
  UNIQUE (source, chat_id, message_id)
);

CREATE INDEX messages_created_at ON messages (created_at);
