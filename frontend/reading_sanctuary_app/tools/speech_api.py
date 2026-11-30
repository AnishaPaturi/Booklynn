"""Bounded SSML parsing and PCM speech events for the local developer API."""

import base64
from dataclasses import dataclass, replace
import io
import re
import wave
import xml.etree.ElementTree as ET

RATE = 24000
MAX_FRAMES = RATE * 120
STYLES = {
    "neutral": (175, 50),
    "warm": (165, 55),
    "upbeat": (195, 61),
    "calm": (150, 43),
    "formal": (175, 46),
}


@dataclass(frozen=True)
class Voice:
    name: str
    speed: int
    pitch: int


def pieces(text):
    for sentence in re.split(r"(?<=[.!?。！？])\s+|\n+", text):
        sentence = sentence.strip()
        while sentence:
            end = min(len(sentence), 260)
            if end < len(sentence):
                space = sentence.rfind(" ", 80, end)
                if space >= 0:
                    end = space
            yield sentence[:end]
            sentence = sentence[end:].strip()


def parse_request(payload, voices):
    if not isinstance(payload, dict):
        raise ValueError("Send a JSON object.")
    name = payload.get("voice", "en-us")
    style = payload.get("style", "neutral")
    if not isinstance(name, str) or name not in voices:
        raise ValueError("Choose a voice from GET /api/speech/voices.")
    if not isinstance(style, str) or style not in STYLES:
        raise ValueError("Choose a supported delivery preset.")
    speed, pitch = STYLES[style]
    voice = Voice(name, speed, pitch)
    plain = payload.get("text")
    ssml = payload.get("ssml")
    if (plain is None) == (ssml is None):
        raise ValueError("Supply exactly one of text or ssml.")
    source = plain if plain is not None else ssml
    if not isinstance(source, str) or not source.strip() or len(source) > 4000:
        raise ValueError("Use up to 4,000 characters.")
    stream = payload.get("stream", False)
    if not isinstance(stream, bool):
        raise ValueError("stream must be true or false.")
    if plain is not None:
        return stream, [("speech", item, voice) for item in pieces(plain)]
    if re.search(r"<!", ssml):
        raise ValueError("SSML declarations and entities are unsupported.")
    try:
        root = ET.fromstring(ssml)
    except ET.ParseError as error:
        raise ValueError("Invalid SSML.") from error
    if root.tag.rsplit("}", 1)[-1] != "speak":
        raise ValueError("SSML requires a speak root.")
    items = []

    def add_text(text, current):
        if text:
            items.extend(("speech", item, current) for item in pieces(text))

    def walk(node, current, depth):
        if depth > 12 or len(items) > 100:
            raise ValueError("SSML is too complex.")
        tag = node.tag.rsplit("}", 1)[-1]
        if tag in {"break", "mark"}:
            if len(node) or (node.text or "").strip():
                raise ValueError("Breaks and marks must be empty.")
            if tag == "mark":
                mark = node.get("name", "").strip()
                if not 0 < len(mark) <= 80:
                    raise ValueError("Provide a mark name up to 80 characters.")
                items.append(("mark", mark, current))
            else:
                interval = re.fullmatch(r"(\d+(?:\.\d+)?)(ms|s)", node.get("time", "250ms"))
                if not interval:
                    raise ValueError("Use a break time such as 250ms or 1s.")
                number, unit = interval.groups()
                seconds = float(number) / (1000 if unit == "ms" else 1)
                if not 0 <= seconds <= 3:
                    raise ValueError("Breaks must be between 0 and 3 seconds.")
                items.append(("pause", seconds, current))
            return
        if tag == "voice":
            attempt = node.get("name")
            if attempt not in voices:
                raise ValueError("Unknown SSML voice.")
            current = replace(current, name=attempt)
        elif tag == "prosody":
            rate = node.get("rate", "100%")
            pitch_offset = node.get("pitch", "0st")
            if not re.fullmatch(r"\d{1,3}%", rate) or not re.fullmatch(r"[+-]?\d{1,2}st", pitch_offset):
                raise ValueError("Prosody accepts a percentage rate and semitone pitch.")
            percent = int(rate[:-1])
            semitones = int(pitch_offset[:-2])
            if not 50 <= percent <= 200 or not -12 <= semitones <= 12:
                raise ValueError("Prosody rate must be 50–200% and pitch ±12st.")
            current = replace(current, speed=round(current.speed * percent / 100),
                              pitch=min(95, max(5, current.pitch + semitones * 3)))
        elif tag not in {"speak", "p", "s"}:
            raise ValueError(f"Unsupported SSML element: {tag}.")
        add_text(node.text, current)
        for child in node:
            walk(child, current, depth + 1)
            add_text(child.tail, current)

    walk(root, voice, 0)
    if len(items) > 100 or not any(kind == "speech" for kind, _, _ in items):
        raise ValueError("Provide readable text in the SSML document.")
    return stream, items


def events(items, synthesize):
    frames = 0
    yield {"type": "format", "encoding": "pcm_s16le", "sampleRate": RATE, "channels": 1}
    for kind, value, voice in items:
        time_ms = round(frames * 1000 / RATE)
        if kind == "mark":
            yield {"type": "mark", "timeMs": time_ms, "name": value}
            continue
        pcm = bytes(round(value * RATE) * 2) if kind == "pause" else synthesize(value, voice)
        if len(pcm) % 2 or frames + len(pcm) // 2 > MAX_FRAMES:
            raise ValueError("The result exceeds the 120-second audio limit.")
        if kind == "speech":
            yield {"type": "segment", "timeMs": time_ms,
                   "endMs": round((frames + len(pcm) // 2) * 1000 / RATE), "text": value}
        for start in range(0, len(pcm), 48000):
            data = pcm[start:start + 48000]
            yield {"type": "audio", "timeMs": round(frames * 1000 / RATE),
                   "data": base64.b64encode(data).decode("ascii")}
            frames += len(data) // 2
    yield {"type": "done", "durationMs": round(frames * 1000 / RATE)}


def wav_bytes(pcm):
    data = io.BytesIO()
    with wave.open(data, "wb") as audio:
        audio.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        audio.writeframes(pcm)
    return data.getvalue()

