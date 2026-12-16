import { Platform } from "react-native";
import { Directory, File, Paths } from "expo-file-system";
import * as Secure from "expo-secure-store";
import { api, OfflineError } from "../api";
import type { EbookManifest } from "./types";

const web = Platform.OS === "web";
const DB_NAME = "booklynn_phase_d_v1";

export type OfflineEbookRecord = {
  key: string; // `${userId}:${bookId}:${fileId}`
  userId: string;
  bookId: string;
  fileId: string;
  fileName: string;
  format: "EPUB" | "PDF" | "TXT";
  byteSize: number;
  downloadedAt: string;
  manifest?: EbookManifest;
  pdfPages?: Record<number, { text: string; pngDataUri?: string }>;
};

export type QueuedSyncMutation = {
  id: string;
  userId: string;
  method: "POST" | "PUT" | "PATCH" | "DELETE";
  path: string;
  body?: Record<string, unknown>;
  createdAt: string;
  description: string;
};

function openWebDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, 1);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains("ebooks")) {
        db.createObjectStore("ebooks", { keyPath: "key" });
      }
      if (!db.objectStoreNames.contains("kv")) {
        db.createObjectStore("kv", { keyPath: "key" });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

async function idbGet<T>(store: string, key: string): Promise<T | undefined> {
  if (!web || typeof indexedDB === "undefined") return undefined;
  const db = await openWebDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, "readonly");
    const req = tx.objectStore(store).get(key);
    req.onsuccess = () => resolve(req.result as T | undefined);
    req.onerror = () => reject(req.error);
  });
}

async function idbPut<T>(store: string, value: T): Promise<void> {
  if (!web || typeof indexedDB === "undefined") return;
  const db = await openWebDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, "readwrite");
    tx.objectStore(store).put(value);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}

async function idbDelete(store: string, key: string): Promise<void> {
  if (!web || typeof indexedDB === "undefined") return;
  const db = await openWebDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, "readwrite");
    tx.objectStore(store).delete(key);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}

async function idbAll<T>(store: string): Promise<T[]> {
  if (!web || typeof indexedDB === "undefined") return [];
  const db = await openWebDb();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(store, "readonly");
    const req = tx.objectStore(store).getAll();
    req.onsuccess = () => resolve((req.result || []) as T[]);
    req.onerror = () => reject(req.error);
  });
}

function nativeCacheDir(): Directory {
  const dir = new Directory(Paths.document, "booklynn-offline");
  if (!dir.exists) dir.create({ intermediates: true });
  return dir;
}

export function offlineEbookKey(userId: string, bookId: string, fileId: string) {
  return `${userId}:${bookId}:${fileId}`;
}

export async function saveOfflineEbook(record: OfflineEbookRecord): Promise<void> {
  if (web) {
    await idbPut("ebooks", record);
    return;
  }
  const dir = nativeCacheDir();
  const f = new File(dir, `${record.key.replace(/[^a-zA-Z0-9_-]/g, "_")}.json`);
  f.write(JSON.stringify(record));
}

export async function getOfflineEbook(
  userId: string,
  bookId: string,
  fileId: string,
): Promise<OfflineEbookRecord | undefined> {
  const key = offlineEbookKey(userId, bookId, fileId);
  if (web) return idbGet<OfflineEbookRecord>("ebooks", key);
  try {
    const dir = nativeCacheDir();
    const f = new File(dir, `${key.replace(/[^a-zA-Z0-9_-]/g, "_")}.json`);
    if (!f.exists) return undefined;
    return JSON.parse(await f.text()) as OfflineEbookRecord;
  } catch {
    return undefined;
  }
}

export async function listOfflineEbooks(userId: string): Promise<OfflineEbookRecord[]> {
  if (!userId) return [];
  if (web) {
    const all = await idbAll<OfflineEbookRecord>("ebooks");
    return all.filter((r) => r.userId === userId);
  }
  try {
    const dir = nativeCacheDir();
    const entries = dir.list();
    const out: OfflineEbookRecord[] = [];
    for (const item of entries) {
      if (item instanceof File && item.name.endsWith(".json")) {
        try {
          const parsed = JSON.parse(await item.text()) as OfflineEbookRecord;
          if (parsed.userId === userId) out.push(parsed);
        } catch {}
      }
    }
    return out;
  } catch {
    return [];
  }
}

export async function removeOfflineEbook(
  userId: string,
  bookId: string,
  fileId: string,
): Promise<void> {
  const key = offlineEbookKey(userId, bookId, fileId);
  if (web) {
    await idbDelete("ebooks", key);
    return;
  }
  try {
    const dir = nativeCacheDir();
    const f = new File(dir, `${key.replace(/[^a-zA-Z0-9_-]/g, "_")}.json`);
    if (f.exists) f.delete();
  } catch {}
}

export async function saveCachedJson<T>(
  userId: string,
  namespace: string,
  value: T,
): Promise<void> {
  if (!userId) return;
  const key = `${userId}:${namespace}`;
  if (web) {
    await idbPut("kv", { key, value, updatedAt: Date.now() }).catch(() => {});
    try {
      localStorage.setItem("bk.cache." + key, JSON.stringify(value));
    } catch {}
    return;
  }
  try {
    const dir = nativeCacheDir();
    const f = new File(dir, `kv_${key.replace(/[^a-zA-Z0-9_-]/g, "_")}.json`);
    f.write(JSON.stringify(value));
  } catch {}
}

export async function loadCachedJson<T>(
  userId: string,
  namespace: string,
): Promise<T | undefined> {
  if (!userId) return undefined;
  const key = `${userId}:${namespace}`;
  if (web) {
    try {
      const row = await idbGet<{ value: T }>("kv", key);
      if (row) return row.value;
    } catch {}
    try {
      const raw = localStorage.getItem("bk.cache." + key);
      return raw ? (JSON.parse(raw) as T) : undefined;
    } catch {
      return undefined;
    }
  }
  try {
    const dir = nativeCacheDir();
    const f = new File(dir, `kv_${key.replace(/[^a-zA-Z0-9_-]/g, "_")}.json`);
    if (!f.exists) return undefined;
    return JSON.parse(await f.text()) as T;
  } catch {
    return undefined;
  }
}

export async function getSyncQueue(userId: string): Promise<QueuedSyncMutation[]> {
  if (!userId) return [];
  const k = "booklynn.syncQueue." + userId;
  if (web) {
    try {
      const raw = localStorage.getItem(k);
      return raw ? (JSON.parse(raw) as QueuedSyncMutation[]) : [];
    } catch {
      return [];
    }
  }
  try {
    const raw = await Secure.getItemAsync(k);
    return raw ? (JSON.parse(raw) as QueuedSyncMutation[]) : [];
  } catch {
    return [];
  }
}

async function setSyncQueue(userId: string, list: QueuedSyncMutation[]): Promise<void> {
  const k = "booklynn.syncQueue." + userId;
  if (web) {
    localStorage.setItem(k, JSON.stringify(list));
    return;
  }
  await Secure.setItemAsync(k, JSON.stringify(list));
}

export async function enqueueSyncMutation(item: QueuedSyncMutation): Promise<QueuedSyncMutation[]> {
  const existing = await getSyncQueue(item.userId);
  if (existing.some((x) => x.id === item.id)) return existing;
  const next = [...existing, item];
  await setSyncQueue(item.userId, next);
  return next;
}

export async function flushSyncQueue(
  userId: string,
  token: string,
): Promise<{ flushed: number; remaining: number; lastError?: string }> {
  if (!userId || !token) return { flushed: 0, remaining: 0 };
  const queue = await getSyncQueue(userId);
  if (!queue.length) return { flushed: 0, remaining: 0 };
  const remaining: QueuedSyncMutation[] = [];
  let flushed = 0;
  let lastError: string | undefined;
  for (let i = 0; i < queue.length; i++) {
    const item = queue[i];
    try {
      await api(
        item.path,
        token,
        item.body,
        undefined,
        false,
        item.method === "POST" ? undefined : (item.method as "PUT" | "DELETE"),
      );
      flushed++;
    } catch (e) {
      if (e instanceof OfflineError) {
        remaining.push(...queue.slice(i));
        lastError = e.message;
        break;
      }
      // Keep non-offline conflicts or errors only if transient 5xx; discard malformed 4xx to avoid blocking queue
      const msg = e instanceof Error ? e.message : "Sync failed";
      lastError = msg;
      if (msg.includes("unavailable")) {
        remaining.push(item);
      }
    }
  }
  await setSyncQueue(userId, remaining);
  return { flushed, remaining: remaining.length, lastError };
}
