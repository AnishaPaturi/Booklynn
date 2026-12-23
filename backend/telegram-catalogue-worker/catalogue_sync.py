"""Opt-in metadata ingestion; never forwards or downloads media."""
import asyncio
import logging
import os
import psycopg
from telethon import TelegramClient, utils
from telethon.tl.types import Channel
from telethon.sessions import StringSession
from telethon.errors import FloodWaitError
from metadata import parse_metadata

logging.basicConfig(level=logging.INFO)

async def discover_channels(client):
    """Inspect matching channel metadata only; never join or read messages."""
    targets = {"good girl's library", "booklyn api test", "booklynn api test"}
    found = set()
    async for dialog in client.iter_dialogs():
        entity = dialog.entity
        if not isinstance(entity, Channel):
            continue
        name = (entity.title or "").replace("’", "'").strip().casefold()
        if name not in targets:
            if "good girl" in name or "library" in name:
                logging.info("Possible source candidate: %r id=%s protected=%s",
                             name, utils.get_peer_id(entity), bool(getattr(entity, "noforwards", False)))
            continue
        found.add(name)
        logging.info("Channel candidate: %s id=%s protected=%s creator=%s admin=%s",
                     name, utils.get_peer_id(entity), bool(getattr(entity, "noforwards", False)),
                     bool(entity.creator), bool(entity.admin_rights))
    logging.info("Channel discovery complete; matched names=%d; source found=%s; destination found=%s",
                 len(found), "good girl's library" in found,
                 bool(found & {"booklyn api test", "booklynn api test"}))

async def sync(client, db):
    sources = db.execute("SELECT channel_id,last_message_id FROM telegram_catalogue.sources WHERE enabled ORDER BY channel_id").fetchall()
    logging.info("Catalogue source query succeeded; enabled sources=%d", len(sources))
    for channel_id, cursor in sources:
        entity = await client.get_entity(channel_id)
        username = getattr(entity, "username", None)
        async for msg in client.iter_messages(entity, min_id=cursor, reverse=True, limit=200):
            metadata = parse_metadata(msg.message or "") if not msg.action else None
            with db.transaction():
                enabled = db.execute("SELECT enabled FROM telegram_catalogue.sources WHERE channel_id=%s FOR UPDATE", (channel_id,)).fetchone()
                if not enabled or not enabled[0]:
                    break
                book_id = None
                if metadata:
                    book_id = db.execute("""
                        INSERT INTO telegram_catalogue.books(title,author,identity_key,description,series,series_number,tropes,genres,cover_url)
                        VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)
                        ON CONFLICT(identity_key) DO UPDATE SET
                        description=COALESCE(telegram_catalogue.books.description,EXCLUDED.description),
                        series=COALESCE(telegram_catalogue.books.series,EXCLUDED.series),
                        series_number=COALESCE(telegram_catalogue.books.series_number,EXCLUDED.series_number),
                        tropes=ARRAY(SELECT DISTINCT unnest(telegram_catalogue.books.tropes || EXCLUDED.tropes)),
                        genres=ARRAY(SELECT DISTINCT unnest(telegram_catalogue.books.genres || EXCLUDED.genres)),
                        cover_url=COALESCE(telegram_catalogue.books.cover_url,EXCLUDED.cover_url),
                        updated_at=now()
                        RETURNING id
                    """, (metadata.title,metadata.author,metadata.identity_key,metadata.description,metadata.series,metadata.series_number,list(metadata.tropes),list(metadata.genres),metadata.cover_url)).fetchone()[0]
                url = f"https://t.me/{username}/{msg.id}" if username else None
                db.execute("""
                    INSERT INTO telegram_catalogue.messages(channel_id,message_id,book_id,message_url,posted_at,state)
                    VALUES (%s,%s,%s,%s,%s,%s)
                    ON CONFLICT(channel_id,message_id) DO NOTHING
                """, (channel_id,msg.id,book_id,url,msg.date,"indexed" if metadata else ("ignored" if msg.action else "review")))
                db.execute("UPDATE telegram_catalogue.sources SET last_message_id=GREATEST(last_message_id,%s),last_synced_at=now() WHERE channel_id=%s", (msg.id,channel_id))

async def run():
    once = os.getenv("CATALOGUE_SYNC_ONCE", "true").lower() == "true"
    interval = max(30,int(os.getenv("CATALOGUE_SYNC_INTERVAL_SECONDS","60")))
    client = TelegramClient(StringSession(os.environ["TELEGRAM_SESSION"]),int(os.environ["TELEGRAM_API_ID"]),os.environ["TELEGRAM_API_HASH"])
    await client.connect()
    try:
        if not await client.is_user_authorized():
            raise RuntimeError("Telegram session is not authorized")
        logging.info("Telegram authentication verified")
        if os.getenv("CATALOGUE_DISCOVER_CHANNELS", "false").lower() == "true":
            await discover_channels(client)
            return
        while True:
            try:
                with psycopg.connect(
                    os.environ["CATALOGUE_JDBC_URL"].removeprefix("jdbc:"),
                    user=os.environ["CATALOGUE_DB_USERNAME"],
                    password=os.environ["CATALOGUE_DB_PASSWORD"],
                    autocommit=True,
                ) as db:
                    tables = db.execute("SELECT to_regclass('telegram_catalogue.sources'), to_regclass('telegram_catalogue.books'), to_regclass('telegram_catalogue.messages')").fetchone()
                    if not all(tables):
                        raise RuntimeError("Catalogue database schema is incomplete")
                    logging.info("Catalogue database connection verified; all three tables present")
                    if not db.execute("SELECT pg_try_advisory_lock(719283645)").fetchone()[0]:
                        logging.warning("Another catalogue worker is active")
                    else:
                        await sync(client,db)
                        logging.info("Catalogue sync completed successfully")
            except FloodWaitError as exc:
                if once:
                    logging.warning("Telegram rate limit; defer until next scheduled run")
                    return
                await asyncio.sleep(exc.seconds+1)
                continue
            except (psycopg.OperationalError, OSError):
                if once:
                    raise
                logging.warning("Temporary connection failure; retrying")
            if once:
                return
            await asyncio.sleep(interval)
    finally:
        await client.disconnect()

if __name__ == "__main__":
    asyncio.run(run())
