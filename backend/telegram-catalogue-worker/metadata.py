"""Conservative parser for explicitly labelled, authorized catalogue posts."""
import re
import unicodedata
from dataclasses import dataclass
import json
from urllib.parse import urlsplit

@dataclass(frozen=True)
class BookMetadata:
    title: str
    author: str
    identity_key: str
    description: str | None = None
    series: str | None = None
    series_number: str | None = None
    tropes: tuple[str, ...] = ()
    genres: tuple[str, ...] = ()
    cover_url: str | None = None

def normalize(value: str) -> str:
    return " ".join(unicodedata.normalize("NFKC", value).casefold().split())

def parse_metadata(text: str) -> BookMetadata | None:
    fields = {}
    active = None
    for line in text.splitlines():
        match = re.match(r"^\s*(title|book title|author|written by|series number|series|description|blurb|synopsis|tropes|genres|genre|cover url)\s*:\s*(.*?)\s*$", line, re.I)
        if match:
            key = match.group(1).lower()
            active = {"book title":"title","written by":"author","blurb":"description","synopsis":"description","genre":"genres"}.get(key,key)
            if active in fields:
                return None
            fields[active] = match.group(2)
        elif active == "description" and line.strip():
            fields[active] += "\n" + line.strip()
        else:
            active = None
    title = fields.get("title", "").strip()
    author = fields.get("author", "").strip()
    if not title or not author or len(title)>500 or len(author)>500:
        return None
    identity = json.dumps([normalize(title), normalize(author)], ensure_ascii=False, separators=(",",":"))
    number = fields.get("series number", "").strip()
    if not re.fullmatch(r"[0-9]{1,6}(?:\.[0-9]{1,4})?", number):
        number = None
    def tags(key: str) -> tuple[str, ...]:
        result = {}
        for item in re.split(r"[,;]", fields.get(key, "")):
            item = item.strip()
            if item and len(item) <= 100:
                result.setdefault(normalize(item), item)
        return tuple(result.values())[:30]

    cover = fields.get("cover url", "").strip()
    try:
        parsed = urlsplit(cover)
        if parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password or len(cover) > 2048:
            cover = None
    except ValueError:
        cover = None
    return BookMetadata(title, author, identity, fields.get("description") or None, fields.get("series") or None, number, tags("tropes"), tags("genres"), cover)
