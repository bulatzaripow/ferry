# ferry

Bridges [Max](https://max.ru) and Telegram in both directions.

## Run on a server

You need a server with Docker, a domain pointing to it, and open ports 80 and 443.

1. **Telegram:** create a group, enable topics (forum mode), add your bot and make it an admin with the "Manage topics" right.
2. **Max:** create a bot and add it to the Max groups you want to forward.
3. **Configure:**
   ```
   cp .env.example .env
   ```
   Fill in `.env`: both bot tokens, the Telegram group id (starts with `-100`), your Telegram user id, `DOMAIN`, `PUBLIC_URL` and two webhook secrets (5-256 chars: letters, digits, `_`, `-`).
4. **Get the Max certificate** (Max API uses the Russian Trusted CA):
   ```
   curl -o certs/russian_trusted_root_ca.pem https://gu-st.ru/content/lending/russian_trusted_root_ca_pem.crt
   ```
   If you still get TLS errors, also put the issuing certificate from https://www.gosuslugi.ru/crt into `certs/`.
5. **Start:**
   ```
   docker compose up -d --build
   curl https://YOUR_DOMAIN/health
   ```
6. **Subscribe the webhooks** (once; repeat if the server was down for more than 8 hours, Max drops the subscription):
   ```
   docker compose run --rm ferry bin/subscribe
   ```
   Subscribing drops the Telegram messages that piled up while the webhook was missing; they are not forwarded. To look at them first, call `deleteWebhook` and then `getUpdates` before running `bin/subscribe`.

The app also checks both subscriptions every 5 minutes and registers them again if they are missing (without dropping anything). It logs `watchdog: ...` lines when it repairs something or when Telegram reports delivery errors.

Logs: `docker compose logs -f ferry`.

## Message archive

Every message received from Max and from the bridged Telegram group is saved in the `messages` table for 30 days, including the ones that are not forwarded. Files themselves are not stored, only the references that came with the message.

## Backups

Once a day the app sends you a compressed copy of the database in a private chat with your bot. Open that chat and press **Start** once, otherwise Telegram does not let the bot write to you. The chat then has two buttons: **Start** and **Configuration**, where you can switch the backups off and on. The copy is sent after `BACKUP_HOUR` (UTC, default 0); if sending fails, it is retried every 10 minutes and logged as `backup: ...`.

The copy contains your messages and is not encrypted. Telegram accepts files from bots up to 50 MB.

To restore, put the downloaded file next to `docker-compose.yml` and run (with its real date):

```
gunzip ferry-2026-01-01.db.gz
docker compose stop ferry
docker compose run --rm -v "$PWD:/restore:ro" ferry sh -c 'cp /restore/ferry-2026-01-01.db /app/data/ferry.db && rm -f /app/data/ferry.db-wal /app/data/ferry.db-shm'
docker compose start ferry
```

## Develop

```
bundle install
bundle exec ruby -Itest -e 'Dir["test/*_test.rb"].each { require_relative _1 }'
```

## Limitations

- Delivery is at-least-once: a rare duplicate is possible after a crash.
- Files from Telegram are limited to 20 MB (Bot API limit).
- Max video circles cannot be forwarded (Max issue); forwarded messages and photo albums are not grouped or supported.
