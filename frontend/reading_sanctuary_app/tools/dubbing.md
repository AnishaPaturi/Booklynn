# Local video dubbing

Open Video Studio from a Reading Sanctuary web build served on localhost. Add a video with speech, select its scene by clicking its timeline timestamp, and open AI dubbing. Load local voices, choose a language or accent, and select Dub selected scene. Dubbing uses that scene's trim and length. Preview and export the video from the timeline. To restore the clip's original audio, select Remove dub.

Keep Ollama running with the default model `qwen2.5:1.5b`, or provide a different installed translation model. The worker also needs Python with `openai-whisper`, a cached multilingual Whisper model, FFmpeg on PATH, and eSpeak NG. The portable eSpeak NG installation in the app's local tool cache is used automatically when available.

From the Flutter app folder, run:

```powershell
./tools/run_dubbing.ps1
```

The worker listens on loopback port 11435. A different cached Whisper model can be selected with `--whisper-model`; a different installed Ollama model can be selected with `--translation-model`. Keep the worker running while dubbing. Media is processed locally and temporary files are removed after each job. The selected clip can be up to 120 seconds and its source file can be up to 50 MB.

Translations are time-aligned by speech segment. Optional source-pitch approximation adjusts synthetic pitch once per segment. The output uses an installed synthetic voice. Original speaker identity, word-level intonation, lip sync, and background sound separation are outside this workflow. The language list comes from eSpeak NG, and translation quality depends on the chosen Ollama model.


## Voice Studio

Open Voice studio in the browser editor. You can change the pitch and speed of a recording or generate narration from the installed voice catalog. The result becomes the project's voiceover and can be downloaded as WAV.

Reference-voice generation requires a compatible F5-TTS CLI and a local F5TTS_v1_Base checkpoint licensed for your intended use. Start the same worker with:

```powershell
./tools/run_dubbing.ps1 --clone-cli 'C:/path/to/f5-tts_infer-cli.exe' --clone-checkpoint 'C:/path/to/model.safetensors'
```

Connect the worker in Voice Studio, choose Generate from a voice reference, and supply an authorized reference recording with its transcript. The reference is used for that generation and is excluded from project files. Only the rendered audio is attached to the project.
