export type DictationSessionState =
  | "Idle"
  | "RequestingPermission"
  | "Connecting"
  | "Listening"
  | "Paused"
  | "Reconnecting"
  | "Finalizing"
  | "Saved"
  | "Failed";

export interface SpeechCapabilityReport {
  speechRecognitionAvailable: boolean;
  microphoneCaptureAvailable: boolean;
  offlineRecognitionSupported: boolean;
  engineLabel: string;
  limitationNote: string;
}

export function detectSpeechCapabilities(): SpeechCapabilityReport {
  const hasWindow = typeof window !== "undefined";
  const SpeechCtor = hasWindow
    ? ((window as unknown as Record<string, unknown>).SpeechRecognition ||
        (window as unknown as Record<string, unknown>).webkitSpeechRecognition)
    : undefined;
  const hasMic = typeof navigator !== "undefined" && !!navigator.mediaDevices?.getUserMedia;
  const speechAvailable = typeof SpeechCtor === "function";

  return {
    speechRecognitionAvailable: speechAvailable,
    microphoneCaptureAvailable: hasMic,
    offlineRecognitionSupported: false,
    engineLabel: speechAvailable ? "Browser Web Speech API (Streaming)" : "Unavailable in current browser",
    limitationNote: speechAvailable
      ? "Browser speech recognition typically requires an active connection and browser microphone permission."
      : "Live transcription is unavailable in this browser/environment; Audio Recording and manual text editing remain available.",
  };
}

export function applySpokenPunctuation(raw: string, enabled: boolean): string {
  if (!enabled) return raw;
  return raw
    .replace(/\bnew paragraph\b/gi, "\n\n")
    .replace(/\bnew line\b/gi, "\n")
    .replace(/\bfull stop\b|\bperiod\b/gi, ".")
    .replace(/\bcomma\b/gi, ",")
    .replace(/\bquestion mark\b/gi, "?")
    .replace(/\bexclamation mark\b|\bexclamation point\b/gi, "!")
    .replace(/\s+([.,?!])/g, "$1");
}

export interface RecognitionCallbacks {
  onStateChange: (state: DictationSessionState) => void;
  onInterim: (segmentId: string, text: string) => void;
  onFinal: (segmentId: string, text: string) => void;
  onError: (code: "permission_denied" | "offline" | "unsupported" | "interrupted" | "unknown", message: string) => void;
}

interface BrowserSpeechRecognition {
  continuous: boolean;
  interimResults: boolean;
  lang: string;
  onstart: (() => void) | null;
  onresult: ((ev: { resultIndex: number; results: ArrayLike<{ isFinal: boolean; 0: { transcript: string } }> }) => void) | null;
  onerror: ((ev: { error: string }) => void) | null;
  onend: (() => void) | null;
  start(): void;
  stop(): void;
  abort(): void;
}

export class SpeechRecognitionService {
  private recognition: BrowserSpeechRecognition | null = null;
  private active = false;
  private paused = false;
  private spokenCommands = true;
  private language = "en-US";
  private emittedResultIndexes = new Set<number>();
  private segmentCounter = 0;
  private activeInterimId = "seg-interim-0";
  private callbacks: RecognitionCallbacks | null = null;

  start(opts: { language: string; spokenCommands: boolean }, callbacks: RecognitionCallbacks): void {
    this.callbacks = callbacks;
    this.language = opts.language;
    this.spokenCommands = opts.spokenCommands;
    this.emittedResultIndexes.clear();

    const SpeechCtor =
      typeof window !== "undefined"
        ? ((window as unknown as Record<string, unknown>).SpeechRecognition ||
            (window as unknown as Record<string, unknown>).webkitSpeechRecognition)
        : undefined;

    if (typeof SpeechCtor !== "function") {
      callbacks.onStateChange("Failed");
      callbacks.onError("unsupported", "Live transcription is unavailable in this browser.");
      return;
    }

    if (typeof navigator !== "undefined" && !navigator.onLine) {
      callbacks.onStateChange("Failed");
      callbacks.onError("offline", "Live transcription is unavailable without a connection on this device.");
      return;
    }

    this.active = true;
    this.paused = false;
    callbacks.onStateChange("Connecting");
    this.spawnRecognizer(SpeechCtor as new () => BrowserSpeechRecognition);
  }

  private spawnRecognizer(SpeechCtor: new () => BrowserSpeechRecognition) {
    const rec = new SpeechCtor();
    rec.continuous = true;
    rec.interimResults = true;
    rec.lang = this.language;
    this.recognition = rec;

    rec.onstart = () => {
      if (this.active && !this.paused) this.callbacks?.onStateChange("Listening");
    };

    rec.onresult = (event) => {
      if (!this.active || this.paused) return;
      let interimBuf = "";
      for (let i = event.resultIndex; i < event.results.length; i++) {
        const res = event.results[i];
        const rawText = res?.[0]?.transcript || "";
        const processed = applySpokenPunctuation(rawText, this.spokenCommands).trim();
        if (!processed) continue;

        if (res.isFinal) {
          if (this.emittedResultIndexes.has(i)) continue;
          this.emittedResultIndexes.add(i);
          const finalId = `seg-${++this.segmentCounter}`;
          this.activeInterimId = `seg-interim-${this.segmentCounter}`;
          this.callbacks?.onFinal(finalId, processed);
          this.callbacks?.onInterim(this.activeInterimId, "");
        } else {
          interimBuf += (interimBuf ? " " : "") + processed;
        }
      }
      if (interimBuf) {
        this.callbacks?.onInterim(this.activeInterimId, interimBuf);
      }
    };

    rec.onerror = (ev) => {
      if (ev.error === "not-allowed" || ev.error === "service-not-allowed") {
        this.active = false;
        this.callbacks?.onStateChange("Failed");
        this.callbacks?.onError("permission_denied", "Allow microphone access to record or dictate your thoughts.");
      } else if (ev.error === "network") {
        this.active = false;
        this.callbacks?.onStateChange("Failed");
        this.callbacks?.onError("offline", "Live transcription is unavailable without a connection on this device.");
      } else if (ev.error === "aborted") {
        this.callbacks?.onError("interrupted", "Speech recognition was interrupted.");
      } else if (ev.error !== "no-speech") {
        this.callbacks?.onError("unknown", `Speech recognition notice: ${ev.error}`);
      }
    };

    rec.onend = () => {
      // Auto-reconnect across continuous browser session limits while active & unpaused
      if (this.active && !this.paused) {
        this.callbacks?.onStateChange("Reconnecting");
        this.emittedResultIndexes.clear();
        setTimeout(() => {
          if (this.active && !this.paused) {
            try {
              rec.start();
            } catch {
              this.callbacks?.onStateChange("Paused");
            }
          }
        }, 250);
      }
    };

    try {
      rec.start();
    } catch {
      this.callbacks?.onStateChange("Failed");
      this.callbacks?.onError("unknown", "Could not start speech recognition session.");
    }
  }

  pause(): void {
    this.paused = true;
    try {
      this.recognition?.stop();
    } catch {
      // ignore
    }
    this.callbacks?.onStateChange("Paused");
  }

  resume(): void {
    if (!this.active) return;
    this.paused = false;
    this.emittedResultIndexes.clear();
    try {
      this.recognition?.start();
      this.callbacks?.onStateChange("Listening");
    } catch {
      this.callbacks?.onStateChange("Paused");
    }
  }

  stop(): void {
    this.active = false;
    this.paused = false;
    this.callbacks?.onStateChange("Finalizing");
    try {
      this.recognition?.stop();
    } catch {
      // ignore
    }
    this.recognition = null;
  }
}

export class RecordingService {
  private stream: MediaStream | null = null;
  private recorder: MediaRecorder | null = null;
  private chunks: BlobPart[] = [];
  private audioCtx: AudioContext | null = null;
  private analyser: AnalyserNode | null = null;
  private meterTimer: number | null = null;

  async startCapture(onLevel: (rms: number) => void): Promise<void> {
    if (!navigator.mediaDevices?.getUserMedia) {
      throw new Error("Microphone capture is unavailable in this browser.");
    }
    this.stream = await navigator.mediaDevices.getUserMedia({ audio: true });
    this.chunks = [];

    // Real AnalyserNode for genuine input levels
    const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (AudioCtx) {
      this.audioCtx = new AudioCtx();
      const source = this.audioCtx.createMediaStreamSource(this.stream);
      this.analyser = this.audioCtx.createAnalyser();
      this.analyser.fftSize = 256;
      source.connect(this.analyser);
      const data = new Uint8Array(this.analyser.frequencyBinCount);
      this.meterTimer = window.setInterval(() => {
        if (!this.analyser) return;
        this.analyser.getByteTimeDomainData(data);
        let sum = 0;
        for (let i = 0; i < data.length; i++) {
          const v = (data[i] - 128) / 128;
          sum += v * v;
        }
        const rms = Math.min(1, Math.sqrt(sum / data.length) * 3.2);
        onLevel(rms);
      }, 75);
    }

    if (typeof MediaRecorder !== "undefined") {
      this.recorder = new MediaRecorder(this.stream);
      this.recorder.ondataavailable = (ev) => {
        if (ev.data && ev.data.size > 0) this.chunks.push(ev.data);
      };
      this.recorder.start(500);
    }
  }

  pauseCapture(): void {
    if (this.recorder?.state === "recording") this.recorder.pause();
  }

  resumeCapture(): void {
    if (this.recorder?.state === "paused") this.recorder.resume();
  }

  async stopCapture(): Promise<{ mimeType: string; dataUrl?: string }> {
    if (this.meterTimer !== null) {
      clearInterval(this.meterTimer);
      this.meterTimer = null;
    }
    await this.audioCtx?.close().catch(() => {});
    this.audioCtx = null;
    this.analyser = null;

    const mimeType = this.recorder?.mimeType || "audio/webm";
    const result = await new Promise<{ mimeType: string; dataUrl?: string }>((resolve) => {
      if (!this.recorder || this.recorder.state === "inactive") {
        resolve({ mimeType });
        return;
      }
      this.recorder.onstop = () => {
        if (this.chunks.length === 0) {
          resolve({ mimeType });
          return;
        }
        const blob = new Blob(this.chunks, { type: mimeType });
        const reader = new FileReader();
        reader.onloadend = () => resolve({ mimeType, dataUrl: typeof reader.result === "string" ? reader.result : undefined });
        reader.onerror = () => resolve({ mimeType });
        reader.readAsDataURL(blob);
      };
      this.recorder.stop();
    });

    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    this.recorder = null;
    return result;
  }
}
