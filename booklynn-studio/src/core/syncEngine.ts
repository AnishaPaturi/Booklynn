import type { SyncOperation, SyncState, TranscriptionDocument } from "../models/types";

export interface SyncConflict {
  id: string;
  entityType: string;
  entityId: string;
  localRevision: number;
  remoteRevision: number;
  summary: string;
  localSnapshot: unknown;
  remoteSnapshot: unknown;
}

const OUTBOX_KEY = "booklynn.studio.outbox.v1";

export function loadPendingOutbox(): SyncOperation[] {
  try {
    const raw = localStorage.getItem(OUTBOX_KEY);
    return raw ? (JSON.parse(raw) as SyncOperation[]) : [];
  } catch {
    return [];
  }
}

export function savePendingOutbox(ops: SyncOperation[]): void {
  try {
    localStorage.setItem(OUTBOX_KEY, JSON.stringify(ops));
  } catch {
    // ignore storage quota errors gracefully
  }
}

export function enqueueSyncOp(
  entityType: string,
  entityId: string,
  action: "upsert" | "delete",
  revision: number,
  payload: unknown
): SyncOperation[] {
  const existing = loadPendingOutbox();
  const op: SyncOperation = {
    opId: `op-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`,
    entityType,
    entityId,
    action,
    revision,
    createdAt: new Date().toISOString(),
    payload,
  };
  const next = [...existing, op];
  savePendingOutbox(next);
  return next;
}

/**
 * Conflict resolution policy:
 * Never apply blind last-write-wins to transcription drafts or reading sessions.
 * Preserves both independent transcription texts cleanly when concurrent edits collide.
 */
export function mergeTranscriptionConflict(
  localDoc: TranscriptionDocument,
  remoteDoc: TranscriptionDocument
): TranscriptionDocument {
  if (localDoc.currentEditedText === remoteDoc.currentEditedText) {
    return {
      ...remoteDoc,
      revision: Math.max(localDoc.revision, remoteDoc.revision) + 1,
      syncStatus: "Synced",
    };
  }
  return {
    ...localDoc,
    currentEditedText: `${localDoc.currentEditedText}\n\n--- Synced Remote Revision ---\n${remoteDoc.currentEditedText}`,
    revision: Math.max(localDoc.revision, remoteDoc.revision) + 1,
    syncStatus: "Review conflict",
  };
}

export function computeSyncStatusLabel(
  online: boolean,
  saving: boolean,
  pendingCount: number,
  conflictsCount: number,
  lastFailed: boolean
): SyncState {
  if (conflictsCount > 0) return "Review conflict";
  if (lastFailed) return "Sync failed";
  if (saving) return "Saving…";
  if (!online && pendingCount > 0) return "Waiting for connection";
  if (!online) return "Saved on this device";
  if (pendingCount > 0) return "Changes pending";
  return "Synced";
}
