import { Platform } from "react-native";
import * as Haptics from "expo-haptics";
import type { AmbientSoundId } from "./types";

class AmbientAudioEngine {
  private ctx: AudioContext | null = null;
  private masterGain: GainNode | null = null;
  private sourceNode: AudioBufferSourceNode | null = null;
  private crackleTimer: ReturnType<typeof setInterval> | null = null;
  private sleepTimer: ReturnType<typeof setTimeout> | null = null;
  private currentSound: AmbientSoundId = "silence";
  private volume = 0.45;
  private paused = false;
  private ducked = false;
  private sleepEndsAt: number | null = null;
  private listeners = new Set<() => void>();

  subscribe(fn: () => void) {
    this.listeners.add(fn);
    return () => {
      this.listeners.delete(fn);
    };
  }

  private emit() {
    this.listeners.forEach((fn) => fn());
  }

  getState() {
    return {
      sound: this.currentSound,
      volume: Math.round(this.volume * 100),
      paused: this.paused,
      ducked: this.ducked,
      sleepRemainingSec: this.sleepEndsAt
        ? Math.max(0, Math.round((this.sleepEndsAt - Date.now()) / 1000))
        : 0,
    };
  }

  private ensureContext(): AudioContext | null {
    if (Platform.OS !== "web" || typeof window === "undefined") return null;
    if (!this.ctx) {
      const AC =
        window.AudioContext ||
        (window as unknown as { webkitAudioContext: typeof AudioContext })
          .webkitAudioContext;
      if (!AC) return null;
      this.ctx = new AC();
      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.value = this.effectiveGain();
      this.masterGain.connect(this.ctx.destination);
    }
    if (this.ctx.state === "suspended") {
      void this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  private effectiveGain() {
    if (this.paused || this.currentSound === "silence") return 0;
    return this.ducked ? this.volume * 0.2 : this.volume * 0.35;
  }

  private updateGain() {
    if (this.masterGain && this.ctx) {
      this.masterGain.gain.setTargetAtTime(
        this.effectiveGain(),
        this.ctx.currentTime,
        0.15,
      );
    }
  }

  private stopNodes() {
    if (this.sourceNode) {
      try {
        this.sourceNode.stop();
        this.sourceNode.disconnect();
      } catch {}
      this.sourceNode = null;
    }
    if (this.crackleTimer) {
      clearInterval(this.crackleTimer);
      this.crackleTimer = null;
    }
  }

  /**
   * Starts an original synthesized Web Audio ambient soundscape (never auto-plays without user action).
   */
  play(sound: AmbientSoundId, volumePct?: number) {
    if (volumePct !== undefined) {
      this.volume = Math.max(0, Math.min(1, volumePct / 100));
    }
    this.currentSound = sound;
    this.paused = false;
    this.stopNodes();
    if (sound === "silence") {
      this.updateGain();
      this.emit();
      return;
    }
    const ctx = this.ensureContext();
    if (!ctx || !this.masterGain) {
      this.emit();
      return;
    }
    const sr = ctx.sampleRate;
    const len = sr * 4;
    const buffer = ctx.createBuffer(1, len, sr);
    const data = buffer.getChannelData(0);
    let lastOut = 0;
    for (let i = 0; i < len; i++) {
      const white = Math.random() * 2 - 1;
      if (sound === "rain") {
        lastOut = (lastOut + 0.06 * white) / 1.06;
        data[i] = lastOut * 2.1 + white * 0.08;
      } else if (sound === "wind") {
        const mod = 0.55 + 0.45 * Math.sin((i / sr) * 0.8);
        lastOut = (lastOut + 0.025 * white) / 1.025;
        data[i] = lastOut * 3.0 * mod;
      } else if (sound === "forest") {
        const breeze = 0.65 + 0.35 * Math.sin((i / sr) * 1.1);
        lastOut = (lastOut + 0.03 * white) / 1.03;
        data[i] = lastOut * 2.2 * breeze;
      } else if (sound === "fireplace") {
        lastOut = (lastOut + 0.04 * white) / 1.04;
        data[i] = lastOut * 2.4;
      } else {
        // cafe quiet murmur
        lastOut = (lastOut + 0.045 * white) / 1.045;
        data[i] = lastOut * 1.8;
      }
    }
    const src = ctx.createBufferSource();
    src.buffer = buffer;
    src.loop = true;

    const filter = ctx.createBiquadFilter();
    filter.type = "lowpass";
    filter.frequency.value =
      sound === "rain"
        ? 1900
        : sound === "fireplace"
          ? 750
          : sound === "wind"
            ? 560
            : sound === "forest"
              ? 1350
              : 950;

    src.connect(filter);
    filter.connect(this.masterGain);
    src.start();
    this.sourceNode = src;

    if (sound === "fireplace") {
      this.crackleTimer = setInterval(() => {
        if (this.paused || !this.ctx || !this.masterGain) return;
        const osc = this.ctx.createOscillator();
        const g = this.ctx.createGain();
        osc.type = "triangle";
        osc.frequency.value = 180 + Math.random() * 620;
        g.gain.setValueAtTime(0.06 * this.volume, this.ctx.currentTime);
        g.gain.exponentialRampToValueAtTime(0.0001, this.ctx.currentTime + 0.045);
        osc.connect(g);
        g.connect(this.masterGain);
        osc.start();
        osc.stop(this.ctx.currentTime + 0.05);
      }, 420);
    }

    this.updateGain();
    this.emit();
  }

  setVolume(volumePct: number) {
    this.volume = Math.max(0, Math.min(1, volumePct / 100));
    this.updateGain();
    this.emit();
  }

  pause() {
    this.paused = true;
    this.updateGain();
    this.emit();
  }

  resume() {
    this.paused = false;
    if (this.currentSound !== "silence" && !this.sourceNode) {
      this.play(this.currentSound);
    } else {
      this.updateGain();
      this.emit();
    }
  }

  setDuckedForNarration(ducked: boolean) {
    this.ducked = ducked;
    this.updateGain();
    this.emit();
  }

  setSleepTimer(minutes: number) {
    if (this.sleepTimer) {
      clearTimeout(this.sleepTimer);
      this.sleepTimer = null;
    }
    if (minutes <= 0) {
      this.sleepEndsAt = null;
      this.emit();
      return;
    }
    this.sleepEndsAt = Date.now() + minutes * 60 * 1000;
    this.sleepTimer = setTimeout(() => {
      this.sleepEndsAt = null;
      this.pause();
    }, minutes * 60 * 1000);
    this.emit();
  }

  playPageTurnSound(enabled: boolean) {
    if (!enabled || Platform.OS !== "web") return;
    try {
      const ctx = this.ensureContext();
      if (!ctx) return;
      const len = Math.floor(ctx.sampleRate * 0.085);
      const buf = ctx.createBuffer(1, len, ctx.sampleRate);
      const ch = buf.getChannelData(0);
      for (let i = 0; i < len; i++) {
        const env = Math.sin((i / len) * Math.PI);
        ch[i] = (Math.random() * 2 - 1) * env * 0.12;
      }
      const src = ctx.createBufferSource();
      src.buffer = buf;
      const filter = ctx.createBiquadFilter();
      filter.type = "bandpass";
      filter.frequency.value = 1800;
      src.connect(filter);
      filter.connect(ctx.destination);
      src.start();
    } catch {}
  }

  triggerHaptic(enabled: boolean, kind: "light" | "medium" | "success" = "light") {
    if (!enabled || Platform.OS === "web") return;
    try {
      if (kind === "success") {
        void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      } else if (kind === "medium") {
        void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium);
      } else {
        void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
      }
    } catch {}
  }
}

export const ambientAudio = new AmbientAudioEngine();
