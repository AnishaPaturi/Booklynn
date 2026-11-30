# Local speech developer API

Start the existing worker with `./tools/run_dubbing.ps1` from the Flutter app folder. The API listens on `http://127.0.0.1:11435`. It is intended for local applications. A browser client on localhost must send `X-Dub-Request: 1`. Native clients can use the API without an Origin header. Requests from other web origins are rejected.

| Method | Path | Result |
| --- | --- | --- |
| GET | /api/speech/voices | Voice codes, languages and delivery presets |
| POST | /api/speech | JSON with a base64 WAV and timing marks |
| POST | /api/speech with stream set to true in the body | Newline-delimited JSON with incremental audio and timing |

Send JSON with exactly one of `text` or `ssml`, an optional `voice` from the catalog, and an optional `style`. For example:

```powershell
$body = @{
  voice = 'en-us'
  style = 'warm'
  ssml = '<speak>Welcome.<break time="300ms"/><mark name="chapter"/><prosody rate="90%" pitch="+2st">Chapter one.</prosody></speak>'
} | ConvertTo-Json
$result = Invoke-RestMethod http://127.0.0.1:11435/api/speech -Method Post -ContentType application/json -Body $body
[IO.File]::WriteAllBytes((Join-Path (Get-Location) 'sample.wav'), [Convert]::FromBase64String($result.audio))
$result.marks
```

Supported SSML tags are `speak`, `p`, `s`, `voice name`, `break time`, `mark name`, and `prosody rate/pitch`. Rates are percentages, pitch is in semitones, and breaks accept milliseconds or seconds up to three seconds. The API supports 4,000 input characters and 120 seconds of rendered audio. The delivery presets adjust synthetic pitch and speaking rate.

For streaming, send `stream: true`, read complete newline-delimited events, then append the decoded audio payloads in order. The initial `format` event reports 24 kHz mono signed 16-bit little-endian PCM. `audio` events contain base64 data and a start time in milliseconds. `segment` events contain the text and measured start and end times. `mark` events report explicit SSML markers. `done` reports total duration. A streaming failure can produce an `error` event instead of `done`.

The worker uses eSpeak NG voices and accepts one synthesis job at a time. This API provides segment timing and explicit marks. Fine-grained word timing, Speechify voice access, and neural emotion controls are outside the current API.

