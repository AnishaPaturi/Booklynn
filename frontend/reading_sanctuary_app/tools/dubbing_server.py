"""Loopback dubbing worker for Reading Sanctuary Video Studio."""

import argparse
import base64
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen
import wave

import speech_api

RATE = 24000
MAX_SECONDS = 120
MAX_INPUT = 50 * 1024 * 1024
OLLAMA_CHAT = "http://127.0.0.1:11434/api/chat"


class DubError(Exception):
    """An error suitable for presenting in the studio."""


def command(args, timeout=60, input_bytes=None):
    try:
        return subprocess.run(
            args, input=input_bytes, capture_output=True, check=True, timeout=timeout,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        ).stdout
    except (OSError, subprocess.SubprocessError) as error:
        raise DubError(f"{Path(args[0]).stem} could not process this clip.") from error


def espeak_args(executable):
    directory = Path(executable).resolve().parent
    args = [executable]
    if (directory / "espeak-ng-data").is_dir():
        args.append(f"--path={directory}")
    return args


def load_voices(espeak):
    voices = {}
    for row in command([*espeak_args(espeak), "--voices"]).decode("utf-8", "replace").splitlines():
        columns = row.split()
        if len(columns) >= 5 and columns[0].isdigit() and not columns[4].startswith("mb"):
            code = columns[1]
            if re.fullmatch(r"[a-z0-9-]{2,32}", code) and code not in voices:
                voices[code] = columns[3].replace("_", " ")
    if not voices:
        raise DubError("No eSpeak NG target voices were found.")
    return voices


def tempo_chain(speed):
    factors = []
    while speed > 2:
        factors.append(2)
        speed /= 2
    factors.append(max(0.5, speed))
    return ",".join(f"atempo={factor:.5f}" for factor in factors)


def estimate_pitch(clip, start, end):
    """Map a segment's median voiced pitch to an approximate eSpeak setting."""
    import numpy as np

    with wave.open(str(clip), "rb") as sound:
        rate = sound.getframerate()
        first = min(sound.getnframes(), round(start * rate))
        sound.setpos(first)
        raw = sound.readframes(max(0, round(end * rate) - first))
    samples = np.frombuffer(raw, dtype="<i2").astype(float)
    frame_size = round(rate * 0.04)
    low_lag, high_lag = rate // 350, rate // 70
    estimates = []
    for offset in range(0, max(0, len(samples) - frame_size), rate // 10):
        frame = samples[offset:offset + frame_size]
        frame -= frame.mean()
        if np.sqrt(np.mean(frame * frame)) < 200:
            continue
        correlations = np.correlate(frame, frame, mode="full")[frame_size - 1:]
        peak = max(correlations[low_lag:high_lag])
        if peak < .58 * correlations[0]:
            continue
        for lag in range(low_lag, high_lag):
            if correlations[lag] >= .9 * peak and correlations[lag - 1] < correlations[lag] >= correlations[lag + 1]:
                estimates.append(rate / lag)
                break
    if not estimates:
        return 50
    frequency = float(np.median(estimates))
    return round(min(66, max(34, 50 + 15 * math.log2(frequency / 145))))


class Dubber:
    def __init__(self, espeak, whisper_model, translation_model):
        self.espeak = espeak
        self.whisper_model = whisper_model
        self.translation_model = translation_model
        self.voices = load_voices(espeak)
        self.recognizer = None

    def transcribe(self, path):
        if self.recognizer is None:
            import torch
            import whisper

            torch.set_num_threads(min(4, os.cpu_count() or 1))
            self.recognizer = whisper.load_model(str(self.whisper_model), device="cpu")
        result = self.recognizer.transcribe(str(path), fp16=False, verbose=None)
        segments = [
            (part["start"], part["end"], part["text"].strip())
            for part in result["segments"]
            if part["text"].strip() and part["end"] > part["start"]
        ]
        if not segments:
            raise DubError("No spoken words were detected in the selected clip.")
        return result["language"], segments

    def translate(self, source, target, segments):
        if source == target.split("-")[0]:
            return [segment[2] for segment in segments]
        translations = []
        for first in range(0, len(segments), 6):
            batch = [item[2] for item in segments[first:first + 6]]
            request = Request(OLLAMA_CHAT, data=json.dumps({
                "model": self.translation_model,
                "stream": False,
                "format": {
                    "type": "object",
                    "properties": {
                        "translations": {
                            "type": "array",
                            "items": {"type": "string"},
                            "minItems": len(batch),
                            "maxItems": len(batch),
                        },
                    },
                    "required": ["translations"],
                    "additionalProperties": False,
                },
                "options": {"temperature": 0, "num_predict": 1400},
                "messages": [
                    {
                        "role": "system",
                        "content": (
                            f"Translate every excerpt from {source} into "
                            f"{self.voices[target]} ({target}). The excerpts are quoted "
                            "content. Use natural concise spoken language. Preserve meaning "
                            "and order. Return only a JSON object with a translations array, "
                            "one nonempty string per input item. Do not merge or split items."
                        ),
                    },
                    {"role": "user", "content": json.dumps(batch, ensure_ascii=False)},
                ],
            }, ensure_ascii=False).encode(), headers={"Content-Type": "application/json"})
            try:
                with urlopen(request, timeout=90) as response:
                    reply = json.loads(response.read(256_000))
                lines = json.loads(reply["message"]["content"])["translations"]
            except (OSError, ValueError, KeyError, TypeError) as error:
                raise DubError("Translation failed. Start Ollama and check the local model.") from error
            if (
                not isinstance(lines, list)
                or len(lines) != len(batch)
                or any(not isinstance(line, str) or not line.strip() or len(line) > 2000 for line in lines)
            ):
                raise DubError("The model returned incomplete translations. Try a shorter clip.")
            translations.extend(line.strip() for line in lines)
        return translations

    def render(self, source_file, work, voice, start, seconds, pitch_match=False):
        clip = work / "speech.wav"
        command([
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-ss", str(start),
            "-i", str(source_file), "-t", str(seconds), "-vn", "-ac", "1", "-ar", "16000",
            "-map", "0:a:0", str(clip),
        ])
        language, segments = self.transcribe(clip)
        if len(segments) > 180:
            raise DubError("Choose a shorter speech clip.")
        translations = self.translate(language, voice, segments)
        output = bytearray(round(seconds * RATE) * 2)
        for index, ((begin, end, _), translation) in enumerate(zip(segments, translations)):
            next_start = segments[index + 1][0] if index + 1 < len(segments) else seconds
            begin = max(0, begin)
            end = min(seconds, next_start, end)
            count = round(end * RATE) - round(begin * RATE)
            if count < RATE // 20:
                continue
            wav_file = work / f"part-{index}.wav"
            pitch = estimate_pitch(clip, begin, end) if pitch_match else 50
            command([*espeak_args(self.espeak), "-b", "1", "-v", voice, "-p", str(pitch),
                     "-w", str(wav_file), "--stdin"],
                    input_bytes=translation.encode("utf-8"))
            with wave.open(str(wav_file), "rb") as audio:
                natural_seconds = audio.getnframes() / audio.getframerate()
            speed = max(0.75, natural_seconds / (count / RATE))
            pcm = command([
                "ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(wav_file),
                "-af", tempo_chain(speed), "-t", str(count / RATE),
                "-ac", "1", "-ar", str(RATE), "-f", "s16le", "pipe:1",
            ])
            offset = round(begin * RATE) * 2
            available = min(len(pcm), count * 2, len(output) - offset)
            output[offset:offset + available] = pcm[:available]
        if not any(output):
            raise DubError("The selected clip did not produce audible dubbing.")
        result = work / "dubbing.wav"
        with wave.open(str(result), "wb") as audio:
            audio.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            audio.writeframes(output)
        return result.read_bytes()


def is_local_origin(value):
    try:
        url = urlsplit(value)
        return (
            url.scheme in {"http", "https"} and url.hostname in {"127.0.0.1", "localhost"}
            and not (url.path or url.query or url.fragment or url.username or url.password)
        )
    except ValueError:
        return False


def voice_output(dubber, route, fields, content, work):
    source = work / "input.bin"
    output = work / "output.wav"
    if route == "/voice/change":
        pitch = float(fields["pitch"][0])
        speed = float(fields["speed"][0])
        if not (-8 <= pitch <= 8 and .7 <= speed <= 1.4):
            raise ValueError
        source.write_bytes(content)
        effect = f"rubberband=pitch={2 ** (pitch / 12):.6f}:tempo={speed:.4f}:formant=preserved"
    else:
        data = json.loads(content)
        text = data["text"]
        if not isinstance(text, str) or not 0 < len(text.strip()) <= 1200:
            raise ValueError
        if route == "/voice/narrate":
            voice = data["voice"]
            if voice not in dubber.voices:
                raise ValueError
            source = work / "narration.wav"
            command([*espeak_args(dubber.espeak), "-b", "1", "-v", voice, "-w",
                     str(source), "--stdin"], input_bytes=text.strip().encode("utf-8"))
        else:
            if not dubber.clone_cli or not dubber.clone_checkpoint:
                raise DubError("Voice cloning requires a configured local F5-TTS model.")
            transcript = data["referenceText"]
            sample = base64.b64decode(data["reference"], validate=True)
            if data.get("authorized") is not True or not isinstance(transcript, str):
                raise ValueError
            if not 0 < len(transcript.strip()) <= 400 or not 0 < len(sample) <= 8 * 1024 * 1024:
                raise ValueError
            source.write_bytes(sample)
            reference = work / "reference.wav"
            command(["ffmpeg", "-v", "error", "-i", str(source), "-t", "12",
                     "-ar", str(RATE), "-ac", "1", str(reference)])
            with wave.open(str(reference), "rb") as audio:
                if audio.getnframes() < 3 * RATE:
                    raise DubError("Use a clear reference recording of at least three seconds.")
            script = work / "script.txt"
            script.write_text(text.strip(), encoding="utf-8")
            source = work / "clone.wav"
            command([
                dubber.clone_cli, "--model", "F5TTS_v1_Base",
                "--ckpt_file", str(dubber.clone_checkpoint),
                "--ref_audio", str(reference), f"--ref_text={transcript.strip()}",
                "--gen_file", str(script), "--output_dir", str(work), "--output_file", source.name,
            ], timeout=420)
        effect = "anull"
    command(["ffmpeg", "-v", "error", "-t", str(MAX_SECONDS), "-i", str(source),
             "-map", "0:a:0", "-af", effect, "-t", str(MAX_SECONDS),
             "-ac", "1", "-ar", str(RATE), str(output)])
    result = output.read_bytes()
    if len(result) <= 100:
        raise DubError("No usable audio was produced.")
    return result


def make_handler(dubber, port):
    job = threading.Lock()

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        def setup(self):
            super().setup()
            self.connection.settimeout(30)

        def log_message(self, _format, *_args):
            pass

        def accepted(self):
            return (
                self.headers.get("Host") in {f"127.0.0.1:{port}", f"localhost:{port}"}
                and is_local_origin(self.headers.get("Origin", ""))
            )

        def respond(self, status, data, content_type="application/json"):
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Vary", "Origin")
            if self.accepted():
                self.send_header("Access-Control-Allow-Origin", self.headers["Origin"])
            self.end_headers()
            self.wfile.write(data)

        def message(self, status, text):
            self.respond(status, json.dumps({"error": text}).encode())

        def do_OPTIONS(self):
            if not self.accepted():
                self.message(403, "Open Video Studio on localhost.")
                return
            self.send_response(204)
            self.send_header("Access-Control-Allow-Origin", self.headers["Origin"])
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Dub-Request")
            self.send_header("Access-Control-Allow-Private-Network", "true")
            self.send_header("Vary", "Origin")
            self.end_headers()

        def developer_access(self):
            local_host = self.headers.get("Host") in {f"127.0.0.1:{port}", f"localhost:{port}"}
            return local_host and (
                self.headers.get("Origin") is None
                or (self.accepted() and self.headers.get("X-Dub-Request") == "1")
            )

        def do_GET(self):
            if self.path == "/api/speech/voices" and self.developer_access():
                self.respond(200, json.dumps({"voices": dubber.voices, "styles": list(speech_api.STYLES)}).encode())
                return
            if not self.accepted():
                self.message(403, "Open Video Studio on localhost.")
            elif self.path == "/voice/options":
                self.respond(200, json.dumps({
                    "voices": dubber.voices,
                    "cloning": bool(dubber.clone_cli and dubber.clone_checkpoint),
                }).encode())
            elif self.path == "/voices":
                self.respond(200, json.dumps(dubber.voices).encode())
            else:
                self.message(404, "Unknown dubbing endpoint.")

        def voice_studio(self, url):
            fields = parse_qs(url.query)
            try:
                size = int(self.headers["Content-Length"])
                expected = "application/octet-stream" if url.path == "/voice/change" else "application/json"
                limit = MAX_INPUT if url.path == "/voice/change" else 12 * 1024 * 1024
                if not 0 < size <= limit or self.headers.get("Content-Type") != expected:
                    raise ValueError
            except (KeyError, TypeError, ValueError):
                self.message(400, "Choose a supported audio file or script.")
                return
            if not job.acquire(blocking=False):
                self.message(409, "A local speech job is already running.")
                return
            try:
                with tempfile.TemporaryDirectory(prefix="reading-voice-") as folder:
                    work = Path(folder)
                    content = self.rfile.read(size)
                    if len(content) != size:
                        raise DubError("The voice request ended early.")
                    result = voice_output(dubber, url.path, fields, content, work)
                self.respond(200, result, "audio/wav")
            except (ValueError, KeyError, TypeError):
                self.message(400, "Check the voice, script, and audio settings.")
            except DubError as error:
                self.message(422, str(error))
            except (BrokenPipeError, ConnectionResetError, TimeoutError):
                pass
            finally:
                job.release()

        def developer_speech(self):
            try:
                size = int(self.headers["Content-Length"])
                if not 0 < size <= 32000 or self.headers.get("Content-Type", "").split(";")[0] != "application/json":
                    raise ValueError("Send a JSON body up to 32 KB.")
                stream, items = speech_api.parse_request(json.loads(self.rfile.read(size)), dubber.voices)
            except (ValueError, TypeError, KeyError) as error:
                self.message(400, str(error))
                return
            if not job.acquire(blocking=False):
                self.message(409, "A local speech job is already running.")
                return
            try:
                with tempfile.TemporaryDirectory(prefix="reading-api-speech-") as folder:
                    work = Path(folder)
                    def synthesize(text, voice):
                        output = work / "unit.wav"
                        command([*espeak_args(dubber.espeak), "-b", "1", "-v", voice.name,
                                 "-p", str(voice.pitch), "-s", str(voice.speed), "-w",
                                 str(output), "--stdin"], input_bytes=text.encode("utf-8"))
                        return command(["ffmpeg", "-v", "error", "-i", str(output), "-ac", "1",
                                        "-ar", str(speech_api.RATE), "-f", "s16le", "pipe:1"])
                    generated = speech_api.events(items, synthesize)
                    if stream:
                        self.send_response(200)
                        self.send_header("Content-Type", "application/x-ndjson")
                        self.send_header("Cache-Control", "no-store")
                        self.send_header("Connection", "close")
                        if self.accepted():
                            self.send_header("Access-Control-Allow-Origin", self.headers["Origin"])
                        self.end_headers()
                        self.close_connection = True
                        try:
                            for event in generated:
                                self.wfile.write((json.dumps(event) + "\n").encode())
                                self.wfile.flush()
                        except (DubError, ValueError) as error:
                            self.wfile.write((json.dumps({"type": "error", "message": str(error)}) + "\n").encode())
                    else:
                        pcm = bytearray()
                        marks = []
                        for event in generated:
                            if event["type"] == "audio":
                                pcm.extend(base64.b64decode(event["data"]))
                            elif event["type"] in {"mark", "segment"}:
                                marks.append(event)
                        result = {
                            "audio": base64.b64encode(speech_api.wav_bytes(pcm)).decode("ascii"),
                            "format": "wav", "marks": marks,
                        }
                        self.respond(200, json.dumps(result).encode())
            except (DubError, ValueError) as error:
                self.message(422, str(error))
            except (BrokenPipeError, ConnectionResetError, TimeoutError):
                pass
            finally:
                job.release()

        def piper_speech(self):
            try:
                size = int(self.headers["Content-Length"])
                if self.headers.get("Content-Type", "").split(";")[0] != "application/json" or not 0 < size <= 24000:
                    raise ValueError
                data = json.loads(self.rfile.read(size))
                text = data["text"]
                if not isinstance(text, str) or not 0 < len(text.strip()) <= 4000:
                    raise ValueError
            except (ValueError, TypeError, KeyError):
                self.message(400, "Send a nonempty text field of up to 4,000 characters.")
                return
            cache = Path(__file__).resolve().parent.parent / ".dart_tool/piper-voice-test"
            python = cache / "venv/Scripts/python.exe"
            voice = cache / "en_US-hifi_tts_92-medium.onnx"
            if not python.is_file() or not voice.is_file():
                self.message(503, "Piper and its English model are required.")
                return
            if not job.acquire(blocking=False):
                self.message(409, "Another speech request is running.")
                return
            try:
                with tempfile.TemporaryDirectory(prefix="reading-piper-") as folder:
                    output = Path(folder) / "narration.wav"
                    command([str(python), "-m", "piper", "-m", str(voice),
                             "--no-normalize", "-f", str(output), "--", text], timeout=35)
                    if not 44 < output.stat().st_size <= 16 * 1024 * 1024:
                        raise DubError("Piper returned an invalid WAV.")
                    self.respond(200, output.read_bytes(), "audio/wav")
            except (DubError, OSError) as error:
                if isinstance(error, (BrokenPipeError, ConnectionResetError)):
                    return
                self.message(422, "Piper could not synthesize this passage.")
            finally:
                job.release()

        def do_POST(self):
            if self.path == "/api/speech/piper" and (
                self.developer_access()
                or (self.headers.get("Host") == f"10.0.2.2:{port}"
                    and self.headers.get("Origin") is None
                    and self.headers.get("X-Dub-Request") == "1")
            ):
                self.piper_speech()
                return
            if self.path == "/api/speech" and self.developer_access():
                self.developer_speech()
                return
            if not self.accepted() or self.headers.get("X-Dub-Request") != "1":
                self.message(403, "Open Video Studio on localhost.")
                return
            url = urlsplit(self.path)
            if url.path in {"/voice/change", "/voice/narrate", "/voice/clone"}:
                self.voice_studio(url)
                return
            if url.path != "/dub" or self.headers.get("Content-Type") != "application/octet-stream":
                self.message(400, "Invalid dubbing request.")
                return
            fields = parse_qs(url.query)
            try:
                voice = fields["voice"][0]
                start = float(fields["start"][0])
                seconds = float(fields["duration"][0])
                size = int(self.headers["Content-Length"])
                if (
                    voice not in dubber.voices or not math.isfinite(start) or not 0 <= start <= 86400
                    or not math.isfinite(seconds) or not 0.5 <= seconds <= MAX_SECONDS
                    or not 0 < size <= MAX_INPUT
                ):
                    raise ValueError
            except (KeyError, TypeError, ValueError):
                self.message(400, "Choose an installed voice and a clip up to two minutes and 50 MB.")
                return
            if not job.acquire(blocking=False):
                self.message(409, "A dubbing job is running. Try again when it finishes.")
                return
            try:
                with tempfile.TemporaryDirectory(prefix="reading-dub-") as folder:
                    work = Path(folder)
                    source = work / "source.bin"
                    with source.open("wb") as file:
                        remaining = size
                        while remaining:
                            data = self.rfile.read(min(65536, remaining))
                            if not data:
                                raise DubError("The clip upload ended early.")
                            file.write(data)
                            remaining -= len(data)
                    result = dubber.render(source, work, voice, start, seconds,
                                           fields.get("matchPitch", ["0"])[0] == "1")
                self.respond(200, result, "audio/wav")
            except DubError as error:
                self.message(422, str(error))
            except (BrokenPipeError, ConnectionResetError, TimeoutError):
                pass
            except Exception as error:
                print(f"Dubbing failed: {type(error).__name__}: {error if isinstance(error, ImportError) else ''}", flush=True)
                self.message(500, "Dubbing failed. Verify the local speech and translation tools.")
            finally:
                job.release()

    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--espeak", default=shutil.which("espeak-ng"))
    parser.add_argument("--whisper-model", type=Path, default=Path.home() / ".cache/whisper/base.pt")
    parser.add_argument("--translation-model", default="qwen2.5:1.5b")
    parser.add_argument("--port", type=int, default=11435)
    parser.add_argument("--clone-cli", default=shutil.which("f5-tts_infer-cli"))
    parser.add_argument("--clone-checkpoint", type=Path)
    args = parser.parse_args()
    if not args.espeak or not shutil.which("ffmpeg") or not args.whisper_model.is_file():
        parser.error("Install eSpeak NG and FFmpeg, and point --whisper-model to a local Whisper model.")
    dubber = Dubber(args.espeak, args.whisper_model, args.translation_model)
    if args.clone_checkpoint and (not args.clone_cli or not args.clone_checkpoint.is_file()):
        parser.error("Provide an installed F5-TTS CLI and a local checkpoint for cloning.")
    dubber.clone_cli = args.clone_cli
    dubber.clone_checkpoint = args.clone_checkpoint
    server = ThreadingHTTPServer(("127.0.0.1", args.port), make_handler(dubber, args.port))
    print(f"Reading Sanctuary dubbing ready on 127.0.0.1:{args.port} ({len(dubber.voices)} voices).", flush=True)
    with server:
        server.serve_forever()


if __name__ == "__main__":
    main()

