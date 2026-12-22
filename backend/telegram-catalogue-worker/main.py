import asyncio
import os
import logging
import psycopg
from telethon import TelegramClient
from telethon.sessions import StringSession
from telethon.errors import FloodWaitError

logging.basicConfig(level=logging.INFO)
SOURCE = -1005754796108
DEST = -1005664573979

async def run():
    if int(os.environ["SOURCE_CHANNEL_ID"]) != SOURCE or int(os.environ["DESTINATION_CHANNEL_ID"]) != DEST:
        raise ValueError("Only authorized test channels are enabled")
    interval = max(10, int(os.getenv("SYNC_INTERVAL_SECONDS", "10")))
    client = TelegramClient(StringSession(os.environ["TELEGRAM_SESSION"]), int(os.environ["TELEGRAM_API_ID"]), os.environ["TELEGRAM_API_HASH"])
    await client.connect()
    try:
        if not await client.is_user_authorized():
            raise RuntimeError("Telegram session is not authorized")
        source = await client.get_entity(SOURCE)
        dest = await client.get_entity(DEST)
        with psycopg.connect(os.environ["WORKER_DATABASE_URL"], autocommit=True) as db:
            if not db.execute("SELECT pg_try_advisory_lock(5754796108)").fetchone()[0]:
                raise RuntimeError("Another worker is active")
            db.execute("""CREATE TABLE IF NOT EXISTS telegram_test_forwarded (
                source_message BIGINT PRIMARY KEY,
                destination_message BIGINT UNIQUE,
                state TEXT NOT NULL CHECK (state IN ('pending','done'))
            )""")
            for i in range(2, 11):
                db.execute("INSERT INTO telegram_test_forwarded VALUES (%s,%s,'done') ON CONFLICT DO NOTHING", (i,i+8))
            while True:
                if db.execute("SELECT 1 FROM telegram_test_forwarded WHERE state='pending' LIMIT 1").fetchone():
                    raise RuntimeError("Uncertain previous delivery; reconcile pending record before restarting")
                last = db.execute("SELECT COALESCE(MAX(source_message),0) FROM telegram_test_forwarded").fetchone()[0]
                async for msg in client.iter_messages(source, min_id=last, reverse=True):
                    if msg.action or not (msg.message or msg.media):
                        continue
                    db.execute("INSERT INTO telegram_test_forwarded VALUES (%s,NULL,'pending')", (msg.id,))
                    while True:
                        try:
                            result = await client.forward_messages(dest, msg)
                            break
                        except FloodWaitError as exc:
                            await asyncio.sleep(exc.seconds + 1)
                    db.execute("UPDATE telegram_test_forwarded SET destination_message=%s,state='done' WHERE source_message=%s", (result.id,msg.id))
                    logging.info("Forwarded test message %s to %s", msg.id,result.id)
                    await asyncio.sleep(1)
                await asyncio.sleep(interval)
    finally:
        await client.disconnect()

if __name__ == "__main__":
    asyncio.run(run())
