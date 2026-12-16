import React, { useEffect, useRef, useState } from "react";
import { Platform, Pressable, Text, TextInput, View } from "react-native";
import { AudioModule, RecordingPresets, useAudioPlayer, useAudioRecorder } from "expo-audio";
import { randomUUID } from "expo-crypto";
import { api, OfflineError } from "../api";
import { palette } from "../model";
import { duration } from "../library/model";
import type { VoiceNoteEntry } from "./types";

type Props = {
  token: string;
  dark: boolean;
  bookId: string;
  chapterTitle?: string;
  voiceNotes: VoiceNoteEntry[];
  onChanged: () => Promise<void>;
};

export function VoiceNotesRecorder({
  token,
  dark,
  bookId,
  chapterTitle,
  voiceNotes,
  onChanged,
}: Props) {
  const c = palette(dark);
  const web = Platform.OS === "web";

  const [recordingState, setRecordingState] = useState<
    "idle" | "recording" | "paused" | "preview"
  >("idle");
  const [elapsedMs, setElapsedMs] = useState(0);
  const [title, setTitle] = useState("");
  const [chapter, setChapter] = useState(chapterTitle || "");
  const [uploading, setUploading] = useState(false);
  const [notice, setNotice] = useState("");
  const [previewUrl, setPreviewUrl] = useState("");
  const [previewBlob, setPreviewBlob] = useState<Blob | null>(null);
  const [previewUri, setPreviewUri] = useState("");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editTitle, setEditTitle] = useState("");

  // Native Expo Audio recorder
  const nativeRecorder = useAudioRecorder(RecordingPresets.HIGH_QUALITY);
  const nativePreviewPlayer = useAudioPlayer(previewUri ? { uri: previewUri } : null);

  // Web MediaRecorder refs
  const mediaRecorderRef = useRef<MediaRecorder | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const chunksRef = useRef<BlobPart[]>([]);
  const tickRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const startedAtRef = useRef(0);
  const accumulatedMsRef = useRef(0);

  // Playback of saved notes
  const [playingId, setPlayingId] = useState<string | null>(null);
  const [audioUrls, setAudioUrls] = useState<Record<string, string>>({});

  useEffect(() => {
    return () => {
      if (tickRef.current) clearInterval(tickRef.current);
      streamRef.current?.getTracks().forEach((t) => t.stop());
      if (previewUrl) URL.revokeObjectURL(previewUrl);
      Object.values(audioUrls).forEach((u) => {
        if (u.startsWith("blob:")) URL.revokeObjectURL(u);
      });
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function startTicker() {
    startedAtRef.current = Date.now();
    if (tickRef.current) clearInterval(tickRef.current);
    tickRef.current = setInterval(() => {
      setElapsedMs(accumulatedMsRef.current + (Date.now() - startedAtRef.current));
    }, 200);
  }

  function pauseTicker() {
    accumulatedMsRef.current += Date.now() - startedAtRef.current;
    if (tickRef.current) {
      clearInterval(tickRef.current);
      tickRef.current = null;
    }
    setElapsedMs(accumulatedMsRef.current);
  }

  async function startRecording() {
    setNotice("");
    accumulatedMsRef.current = 0;
    setElapsedMs(0);
    if (previewUrl) {
      URL.revokeObjectURL(previewUrl);
      setPreviewUrl("");
    }
    setPreviewBlob(null);
    setPreviewUri("");

    if (web) {
      if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === "undefined") {
        setNotice("Microphone recording is not supported in this browser context.");
        return;
      }
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
        streamRef.current = stream;
        chunksRef.current = [];
        const mr = new MediaRecorder(stream);
        mr.ondataavailable = (ev) => {
          if (ev.data.size > 0) chunksRef.current.push(ev.data);
        };
        mr.onstop = () => {
          const blob = new Blob(chunksRef.current, { type: mr.mimeType || "audio/webm" });
          const url = URL.createObjectURL(blob);
          setPreviewBlob(blob);
          setPreviewUrl(url);
          setRecordingState("preview");
          stream.getTracks().forEach((t) => t.stop());
        };
        mediaRecorderRef.current = mr;
        mr.start(250);
        setRecordingState("recording");
        startTicker();
      } catch {
        setNotice("Microphone permission denied or unavailable. Enable microphone access in browser settings.");
      }
      return;
    }

    try {
      const perm = await AudioModule.requestRecordingPermissionsAsync();
      if (!perm.granted) {
        setNotice("Microphone permission denied. Enable microphone access in device settings.");
        return;
      }
      await AudioModule.setAudioModeAsync({
        allowsRecording: true,
        playsInSilentMode: true,
      });
      await nativeRecorder.prepareToRecordAsync();
      nativeRecorder.record();
      setRecordingState("recording");
      startTicker();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not start recording.");
    }
  }

  function pauseRecording() {
    pauseTicker();
    if (web && mediaRecorderRef.current?.state === "recording") {
      mediaRecorderRef.current.pause();
      setRecordingState("paused");
    } else if (!web) {
      nativeRecorder.pause();
      setRecordingState("paused");
    }
  }

  function resumeRecording() {
    startTicker();
    if (web && mediaRecorderRef.current?.state === "paused") {
      mediaRecorderRef.current.resume();
      setRecordingState("recording");
    } else if (!web) {
      nativeRecorder.record();
      setRecordingState("recording");
    }
  }

  async function stopRecording() {
    if (recordingState === "recording") pauseTicker();
    if (web) {
      if (mediaRecorderRef.current && mediaRecorderRef.current.state !== "inactive") {
        mediaRecorderRef.current.stop();
      }
      return;
    }
    try {
      await nativeRecorder.stop();
      setPreviewUri(nativeRecorder.uri || "");
      setRecordingState("preview");
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not stop recording.");
    }
  }

  function discardPreview() {
    if (previewUrl) URL.revokeObjectURL(previewUrl);
    setPreviewUrl("");
    setPreviewBlob(null);
    setPreviewUri("");
    setElapsedMs(0);
    setRecordingState("idle");
  }

  async function saveVoiceNote() {
    setUploading(true);
    setNotice("");
    try {
      const form = new FormData();
      if (web && previewBlob) {
        form.append("file", previewBlob, `voice-note-${Date.now()}.webm`);
      } else if (!web && previewUri) {
        form.append("file", {
          uri: previewUri,
          name: `voice-note-${Date.now()}.m4a`,
          type: "audio/m4a",
        } as unknown as Blob);
      } else {
        throw Error("No recorded audio found.");
      }
      form.append("title", title.trim() || `Voice Note (${new Date().toLocaleDateString()})`);
      if (chapter.trim()) form.append("chapterTitle", chapter.trim());
      form.append("durationMs", String(Math.max(1000, elapsedMs)));
      form.append("clientId", randomUUID());

      await api(`/books/${bookId}/voice-notes`, token, form);
      discardPreview();
      setTitle("");
      await onChanged();
      setNotice("Voice note saved to your book Journal.");
    } catch (e) {
      if (e instanceof OfflineError) {
        setNotice("You appear offline. Reconnect to upload this voice recording.");
      } else {
        setNotice(e instanceof Error ? e.message : "Could not upload voice note.");
      }
    } finally {
      setUploading(false);
    }
  }

  async function loadAudioForPlayback(vn: VoiceNoteEntry) {
    if (audioUrls[vn.id]) {
      setPlayingId(playingId === vn.id ? null : vn.id);
      return;
    }
    try {
      const blob = await api<Blob>(
        `/books/${bookId}/voice-notes/${vn.id}/audio`,
        token,
        undefined,
        undefined,
        true,
      );
      if (web) {
        const url = URL.createObjectURL(blob);
        setAudioUrls((old) => ({ ...old, [vn.id]: url }));
        setPlayingId(vn.id);
      } else {
        const reader = new FileReader();
        reader.onload = () => {
          if (typeof reader.result === "string") {
            setAudioUrls((old) => ({ ...old, [vn.id]: reader.result as string }));
            setPlayingId(vn.id);
          }
        };
        reader.readAsDataURL(blob);
      }
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not load voice recording.");
    }
  }

  async function renameVoiceNote(vn: VoiceNoteEntry) {
    if (!editTitle.trim()) return;
    try {
      await api(
        `/books/${bookId}/voice-notes/${vn.id}`,
        token,
        { title: editTitle.trim() },
        undefined,
        false,
        "PATCH",
      );
      setEditingId(null);
      await onChanged();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not rename voice note.");
    }
  }

  async function requestTranscription(vn: VoiceNoteEntry) {
    try {
      const res = await api<{ status: string; message: string }>(
        `/books/${bookId}/voice-notes/${vn.id}/transcribe`,
        token,
        {},
      );
      setNotice(res.message);
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Transcription unavailable.");
    }
  }

  async function deleteVoiceNote(vn: VoiceNoteEntry) {
    try {
      await api(`/books/${bookId}/voice-notes/${vn.id}`, token, undefined, undefined, false, "DELETE");
      await onChanged();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : "Could not delete voice note.");
    }
  }

  return (
    <View style={{ gap: 12 }}>
      <View
        style={{
          backgroundColor: c.well,
          borderRadius: 11,
          borderWidth: 1,
          borderColor: c.line,
          padding: 14,
          gap: 10,
        }}
      >
        <Text style={{ fontFamily: "Title", fontSize: 19, color: c.ink }}>
          Record a Personal Voice Note
        </Text>
        <Text style={{ fontFamily: "Mono", fontSize: 13, color: recordingState === "recording" ? c.accent : c.meta }}>
          {recordingState === "idle"
            ? "Ready — recording starts only when you press Record."
            : `${recordingState.toUpperCase()} · ${duration(Math.floor(elapsedMs / 1000))}`}
        </Text>

        {recordingState === "idle" && (
          <Pressable
            accessibilityRole="button"
            onPress={() => void startRecording()}
            style={{ alignSelf: "flex-start", backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 9 }}
          >
            <Text style={{ color: "#fffaf1", fontWeight: "600" }}>🎙 Start Recording</Text>
          </Pressable>
        )}

        {(recordingState === "recording" || recordingState === "paused") && (
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            {recordingState === "recording" ? (
              <Pressable onPress={pauseRecording} style={{ backgroundColor: c.brass, paddingHorizontal: 13, paddingVertical: 9, borderRadius: 8 }}>
                <Text style={{ color: "#241812", fontWeight: "600" }}>Pause</Text>
              </Pressable>
            ) : (
              <Pressable onPress={resumeRecording} style={{ backgroundColor: c.green, paddingHorizontal: 13, paddingVertical: 9, borderRadius: 8 }}>
                <Text style={{ color: "#fff" }}>Resume</Text>
              </Pressable>
            )}
            <Pressable onPress={() => void stopRecording()} style={{ backgroundColor: c.accent, paddingHorizontal: 13, paddingVertical: 9, borderRadius: 8 }}>
              <Text style={{ color: "#fff" }}>Stop & Preview</Text>
            </Pressable>
          </View>
        )}

        {recordingState === "preview" && (
          <View style={{ gap: 8 }}>
            {web && !!previewUrl && (
              <audio src={previewUrl} controls style={{ width: "100%" }} />
            )}
            {!web && !!previewUri && (
              <Pressable
                onPress={() => nativePreviewPlayer.play()}
                style={{ alignSelf: "flex-start", backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 12, paddingVertical: 8, borderRadius: 8 }}
              >
                <Text style={{ color: c.ink }}>▶ Preview Recording</Text>
              </Pressable>
            )}
            <TextInput
              value={title}
              onChangeText={setTitle}
              placeholder="Voice note title (e.g. Chapter 10 theory)"
              placeholderTextColor={c.meta}
              style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
            />
            <TextInput
              value={chapter}
              onChangeText={setChapter}
              placeholder="Chapter / location (optional)"
              placeholderTextColor={c.meta}
              style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, borderRadius: 8, padding: 10, color: c.ink }}
            />
            <View style={{ flexDirection: "row", gap: 8 }}>
              <Pressable
                disabled={uploading}
                onPress={() => void saveVoiceNote()}
                style={{ backgroundColor: c.accent, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: "#fffaf1", fontWeight: "600" }}>
                  {uploading ? "Uploading…" : "Save Voice Note"}
                </Text>
              </Pressable>
              <Pressable
                onPress={discardPreview}
                style={{ backgroundColor: c.paper, borderWidth: 1, borderColor: c.line, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 8 }}
              >
                <Text style={{ color: c.ink }}>Discard</Text>
              </Pressable>
            </View>
          </View>
        )}

        {!!notice && <Text style={{ color: c.body, fontSize: 13 }}>{notice}</Text>}
      </View>

      {voiceNotes.map((vn) => (
        <View
          key={vn.id}
          style={{
            backgroundColor: c.paper,
            borderRadius: 10,
            borderWidth: 1,
            borderColor: c.line,
            padding: 13,
            gap: 8,
          }}
        >
          {editingId === vn.id ? (
            <View style={{ flexDirection: "row", gap: 8 }}>
              <TextInput
                value={editTitle}
                onChangeText={setEditTitle}
                style={{ flex: 1, backgroundColor: c.well, borderWidth: 1, borderColor: c.line, borderRadius: 7, padding: 8, color: c.ink }}
              />
              <Pressable onPress={() => void renameVoiceNote(vn)} style={{ backgroundColor: c.accent, paddingHorizontal: 12, justifyContent: "center", borderRadius: 7 }}>
                <Text style={{ color: "#fff" }}>Save</Text>
              </Pressable>
            </View>
          ) : (
            <Text style={{ fontFamily: "Title", fontSize: 18, color: c.ink }}>{vn.title}</Text>
          )}
          <Text style={{ fontFamily: "Mono", fontSize: 11, color: c.meta }}>
            {duration(Math.round((vn.duration_ms || 0) / 1000))} · {vn.chapter_title || "Book-level note"} · {vn.created_at.slice(0, 10)}
          </Text>
          {playingId === vn.id && web && audioUrls[vn.id] && (
            <audio src={audioUrls[vn.id]} controls autoPlay style={{ width: "100%" }} />
          )}
          {!!vn.transcript && (
            <Text style={{ fontFamily: "Body", fontSize: 13, color: c.body }}>{vn.transcript}</Text>
          )}
          <View style={{ flexDirection: "row", gap: 8, flexWrap: "wrap" }}>
            <Pressable onPress={() => void loadAudioForPlayback(vn)} style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}>
              <Text style={{ color: c.ink, fontSize: 12 }}>
                {playingId === vn.id ? "Hide Player" : "▶ Play"}
              </Text>
            </Pressable>
            <Pressable
              onPress={() => {
                setEditingId(vn.id);
                setEditTitle(vn.title);
              }}
              style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}
            >
              <Text style={{ color: c.ink, fontSize: 12 }}>Rename</Text>
            </Pressable>
            <Pressable onPress={() => void requestTranscription(vn)} style={{ backgroundColor: c.well, paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}>
              <Text style={{ color: c.ink, fontSize: 12 }}>Transcribe</Text>
            </Pressable>
            <Pressable onPress={() => void deleteVoiceNote(vn)} style={{ backgroundColor: "#7A2E2422", paddingHorizontal: 10, paddingVertical: 7, borderRadius: 7 }}>
              <Text style={{ color: c.accent, fontSize: 12 }}>Delete</Text>
            </Pressable>
          </View>
        </View>
      ))}
    </View>
  );
}
