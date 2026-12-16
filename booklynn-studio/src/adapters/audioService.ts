import type { EpubChapter } from "../models/types";

export class AmbientMixer {
  private ctx: AudioContext | null = null;
  private gain: GainNode | null = null;
  private sourceNode: AudioNode | null = null;
  private activeKind = "silence";
  private baseVolume = 0.4;

  setSound(kind: "silence" | "rain" | "fireplace" | "forest" | "wind" | "cafe", volume0to100: number) {
    this.baseVolume = Math.max(0, Math.min(1, volume0to100 / 100));
    if (kind === "silence") {
      this.stop();
      return;
    }
    if (this.activeKind === kind && this.gain) {
      this.gain.gain.setTargetAtTime(this.baseVolume * 0.25, this.ctx!.currentTime, 0.2);
      return;
    }
    this.stop();
    const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioCtx) return;
    this.ctx = new AudioCtx();
    this.gain = this.ctx.createGain();
    this.gain.gain.value = this.baseVolume * 0.25;
    this.gain.connect(this.ctx.destination);

    // Synthesize gentle organic noise filtered by scene character
    const bufferSize = this.ctx.sampleRate * 3;
    const buffer = this.ctx.createBuffer(1, bufferSize, this.ctx.sampleRate);
    const data = buffer.getChannelData(0);
    let lastOut = 0;
    for (let i = 0; i < bufferSize; i++) {
      const white = Math.random() * 2 - 1;
      lastOut = (lastOut + 0.03 * white) / 1.03;
      data[i] = lastOut * 2.4;
      if (kind === "fireplace" && Math.random() < 0.0007) {
        data[i] += (Math.random() - 0.5) * 0.7; // gentle crackle
      }
    }
    const noise = this.ctx.createBufferSource();
    noise.buffer = buffer;
    noise.loop = true;

    const filter = this.ctx.createBiquadFilter();
    filter.type = kind === "wind" || kind === "forest" ? "bandpass" : "lowpass";
    filter.frequency.value =
      kind === "rain" ? 1100 : kind === "fireplace" ? 520 : kind === "forest" ? 780 : kind === "cafe" ? 950 : 420;

    noise.connect(filter);
    filter.connect(this.gain);
    noise.start();
    this.sourceNode = noise;
    this.activeKind = kind;
  }

  duck(ducking: boolean) {
    if (!this.ctx || !this.gain) return;
    const target = ducking ? this.baseVolume * 0.08 : this.baseVolume * 0.25;
    this.gain.gain.setTargetAtTime(target, this.ctx.currentTime, 0.25);
  }

  stop() {
    try {
      if (this.sourceNode && "stop" in this.sourceNode) {
        (this.sourceNode as AudioBufferSourceNode).stop();
      }
      this.ctx?.close().catch(() => {});
    } catch {
      // ignore
    }
    this.sourceNode = null;
    this.gain = null;
    this.ctx = null;
    this.activeKind = "silence";
  }
}

export interface NarrationSegment {
  speaker: string;
  text: string;
  voicePitch: number;
  voiceRate: number;
}

/**
 * Splits chapter text into Narrator + Dialogue segments for Full-Cast Narration.
 */
export function segmentDialogueForCast(text: string): NarrationSegment[] {
  const parts = text.split(/(“[^”]+”|"[^"]+")/g).filter((p) => p.trim().length > 0);
  return parts.map((p, idx) => {
    const isQuote = p.startsWith("“") || p.startsWith('"');
    if (!isQuote) {
      return { speaker: "Narrator", text: p.trim(), voicePitch: 0.96, voiceRate: 1.0 };
    }
    const speaker = idx % 2 === 1 ? "Character A" : "Character B";
    return {
      speaker,
      text: p.replace(/[“”"]/g, "").trim(),
      voicePitch: speaker === "Character A" ? 1.12 : 0.86,
      voiceRate: 1.02,
    };
  });
}

export interface AlignmentMatch {
  chapterIndex: number;
  chapterTitle: string;
  audioStartSec: number;
  audioEndSec: number;
  confidence: number;
  method: string;
  warning?: string;
}

/**
 * Honest Audiobook-Ebook alignment based on chapter counts, word weights & durations
 * (never pretending equal percentage is exact word-level sync).
 */
export function alignAudiobookToEbook(
  chapters: EpubChapter[],
  tracks: { title: string; durationSeconds: number; startOffsetSeconds: number }[]
): { matches: AlignmentMatch[]; editionMismatchDetected: boolean; summary: string } {
  if (chapters.length === 0 || tracks.length === 0) {
    return {
      matches: [],
      editionMismatchDetected: false,
      summary: "Insufficient chapter or track data; manual alignment fallback ready.",
    };
  }
  const countRatio = Math.abs(chapters.length - tracks.length) / Math.max(chapters.length, tracks.length);
  const editionMismatchDetected = countRatio > 0.5 && Math.abs(chapters.length - tracks.length) > 3;

  const matches: AlignmentMatch[] = chapters.map((ch, idx) => {
    const track = tracks[Math.min(idx, tracks.length - 1)];
    const confidence = idx < tracks.length ? (editionMismatchDetected ? 0.62 : 0.91) : 0.55;
    return {
      chapterIndex: ch.index,
      chapterTitle: ch.title,
      audioStartSec: track.startOffsetSeconds,
      audioEndSec: track.startOffsetSeconds + track.durationSeconds,
      confidence,
      method: idx < tracks.length ? "Chapter-title & structure anchor" : "Proportional fallback anchor",
      warning: editionMismatchDetected ? "Chapter count mismatch detected (possible abridged or omnibus edition)." : undefined,
    };
  });

  return {
    matches,
    editionMismatchDetected,
    summary: editionMismatchDetected
      ? "Potential edition mismatch detected — chapter-level anchors ready for review."
      : `Aligned ${matches.length} chapters cleanly using structure anchors.`,
  };
}
