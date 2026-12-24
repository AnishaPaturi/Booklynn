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
    """Identify the sole intended catalogue source without reading messages."""
    targets = {"booklyn source test", "booklynn source test"}
    matches = 0
    async for dialog in client.iter_dialogs():
        entity = dialog.entity
        if not isinstance(entity, Channel):
            continue
        name = (entity.title or "").strip().casefold()
        if name not in targets:
            continue
        matches += 1
        logging.info("Source candidate: %r id=%s protected=%s creator=%s admin=%s",
                     name, utils.get_peer_id(entity), bool(getattr(entity, "noforwards", False)),
                     bool(entity.creator), bool(entity.admin_rights))
    logging.info("Source discovery complete; candidates=%d; unique=%s", matches, matches == 1)

async def inspect_test_message(client):
    """Locate only the synthetic fixture; do not write to the catalogue."""
    entity = await client.get_entity(-1005754796108)
    if not isinstance(entity, Channel) or not entity.creator or getattr(entity, "noforwards", False):
        raise RuntimeError("Test source ownership or access check failed")
    if (entity.title or "").strip().casefold() not in {"booklyn source test", "booklynn source test"}:
        raise RuntimeError("Test source name mismatch")
    matches = []
    async for msg in client.iter_messages(entity, search="The Midnight Garden", limit=20):
        metadata = parse_metadata(msg.message or "") if not msg.action else None
        if metadata and metadata.title == "The Midnight Garden" and metadata.author == "Alex Example" and metadata.description == "A fictional book created to test Booklynn's Discovery catalogue.":
            matches.append(msg.id)
    logging.info("Synthetic fixture discovery complete; matches=%d; message_id=%s",
                 len(matches), matches[0] if len(matches) == 1 else None)

async def import_test_message(client, db):
    """Import only the verified synthetic fixture, without enabling the source."""
    channel_id = -1005754796108
    entity = await client.get_entity(channel_id)
    if not isinstance(entity, Channel) or not entity.creator or getattr(entity, "noforwards", False):
        raise RuntimeError("Test source access check failed")
    if (entity.title or "").strip().casefold() not in {"booklyn source test", "booklynn source test"}:
        raise RuntimeError("Test source name mismatch")
    msg = await client.get_messages(entity, ids=1684)
    metadata = parse_metadata(msg.message or "") if msg and not msg.action else None
    if not metadata or metadata.title != "The Midnight Garden" or metadata.author != "Alex Example" or metadata.description != "A fictional book created to test Booklynn's Discovery catalogue.":
        raise RuntimeError("Synthetic fixture mismatch")
    with db.transaction():
        source = db.execute("SELECT enabled FROM telegram_catalogue.sources WHERE channel_id=%s FOR UPDATE", (channel_id,)).fetchone()
        if not source or source[0]:
            raise RuntimeError("Expected disabled test source")
        book_id = db.execute("""
            INSERT INTO telegram_catalogue.books(title,author,identity_key,description,tropes,genres)
            VALUES (%s,%s,%s,%s,%s,%s)
            ON CONFLICT(identity_key) DO UPDATE SET description=EXCLUDED.description,
                tropes=EXCLUDED.tropes, genres=EXCLUDED.genres
            RETURNING id
        """, (metadata.title,metadata.author,metadata.identity_key,metadata.description,list(metadata.tropes),list(metadata.genres))).fetchone()[0]
        db.execute("""
            INSERT INTO telegram_catalogue.messages(channel_id,message_id,book_id,message_url,posted_at,state)
            VALUES (%s,%s,%s,%s,%s,'indexed')
            ON CONFLICT(channel_id,message_id) DO NOTHING
        """, (channel_id,msg.id,book_id,f"https://t.me/c/{entity.id}/{msg.id}",msg.date))
    logging.info("Synthetic fixture imported; message_id=%s book_id=%s", msg.id, book_id)

async def activate_new_posts(client, db):
    """Set the initial cursor to the current channel head, never backfill."""
    channel_id = -1005754796108
    entity = await client.get_entity(channel_id)
    if not isinstance(entity, Channel) or not entity.creator or getattr(entity, "noforwards", False):
        raise RuntimeError("Source ownership or access check failed")
    if (entity.title or "").strip().casefold() not in {"booklyn source test", "booklynn source test"}:
        raise RuntimeError("Source name mismatch")
    latest = await client.get_messages(entity, limit=1)
    cursor = latest[0].id if latest else 0
    with db.transaction():
        db.execute("SELECT pg_advisory_xact_lock(719283645)")
        row = db.execute("SELECT enabled FROM telegram_catalogue.sources WHERE channel_id=%s FOR UPDATE", (channel_id,)).fetchone()
        if not row:
            raise RuntimeError("Source not registered")
        if not row[0]:
            db.execute("UPDATE telegram_catalogue.sources SET enabled=true,last_message_id=GREATEST(last_message_id,%s),display_name='Booklyn Source Test' WHERE channel_id=%s", (cursor,channel_id))
            logging.info("New-post synchronization activated; initial cursor=%s", cursor)

async def sync(client, db):
    sources = db.execute("SELECT channel_id,last_message_id FROM telegram_catalogue.sources WHERE enabled AND channel_id=-1005754796108 ORDER BY channel_id").fetchall()
    logging.info("Catalogue source query succeeded; enabled sources=%d", len(sources))
    for channel_id, cursor in sources:
        entity = await client.get_entity(channel_id)
        if not isinstance(entity, Channel) or not entity.creator or getattr(entity, "noforwards", False) or (entity.title or "").strip().casefold() not in {"booklyn source test", "booklynn source test"}:
            raise RuntimeError("Source authorization check failed")
        username = getattr(entity, "username", None)
        async for msg in client.iter_messages(entity, min_id=cursor, reverse=True, limit=200):
            body = msg.message or ""
            authorized = any(line.strip().casefold() == "catalogue authorized: yes" for line in body.splitlines()) and not msg.fwd_from
            metadata = parse_metadata("\n".join(line for line in body.splitlines() if line.strip().casefold() != "catalogue authorized: yes")) if authorized and not msg.action else None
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
                if not url and isinstance(entity, Channel) and bool(getattr(entity, "creator", False)) and not getattr(entity, "noforwards", False):
                    url = f"https://t.me/c/{entity.id}/{msg.id}"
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
        if os.getenv("CATALOGUE_IMPORT_TEST_MESSAGE", "false").lower() == "true":
            with psycopg.connect(os.environ["CATALOGUE_JDBC_URL"].removeprefix("jdbc:"), user=os.environ["CATALOGUE_DB_USERNAME"], password=os.environ["CATALOGUE_DB_PASSWORD"], autocommit=True) as db:
                await import_test_message(client, db)
            return
        if os.getenv("CATALOGUE_INSPECT_TEST_MESSAGE", "false").lower() == "true":
            await inspect_test_message(client)
            return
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
                        if os.getenv("CATALOGUE_ENABLE_NEW_POSTS", "false").lower() == "true":
                            await activate_new_posts(client, db)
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
