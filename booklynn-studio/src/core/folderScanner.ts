import type { FolderScanItem, PersonalBook } from "../models/types";

export async function sha256Hex(buffer: ArrayBuffer): Promise<string> {
  if (typeof crypto !== "undefined" && crypto.subtle) {
    const hash = await crypto.subtle.digest("SHA-256", buffer);
    return Array.from(new Uint8Array(hash))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
  }
  // Deterministic fallback for restricted environments
  const bytes = new Uint8Array(buffer);
  let h = 2166136261;
  for (let i = 0; i < Math.min(bytes.length, 65536); i++) {
    h ^= bytes[i];
    h = Math.imul(h, 16777619);
  }
  return `fnv1a-${(h >>> 0).toString(16)}-${bytes.length}`;
}

export function detectFileTypeFromBytes(
  fileName: string,
  headerBytes: Uint8Array
): FolderScanItem["detectedType"] {
  const lower = fileName.toLowerCase();
  if (headerBytes.length === 0) return "CORRUPTED";

  // %PDF-
  if (
    headerBytes.length >= 4 &&
    headerBytes[0] === 0x25 &&
    headerBytes[1] === 0x50 &&
    headerBytes[2] === 0x44 &&
    headerBytes[3] === 0x46
  ) {
    return "PDF";
  }

  // PK\x03\x04 (ZIP -> EPUB)
  if (
    headerBytes.length >= 4 &&
    headerBytes[0] === 0x50 &&
    headerBytes[1] === 0x4b &&
    (headerBytes[2] === 0x03 || headerBytes[2] === 0x05)
  ) {
    if (lower.endsWith(".epub")) return "EPUB";
    return "UNSUPPORTED";
  }

  // ID3 or MPEG sync word (MP3)
  if (
    (headerBytes.length >= 3 && headerBytes[0] === 0x49 && headerBytes[1] === 0x44 && headerBytes[2] === 0x33) ||
    (headerBytes.length >= 2 && headerBytes[0] === 0xff && (headerBytes[1] & 0xe0) === 0xe0)
  ) {
    return "AUDIO";
  }

  // MP4 / M4A / M4B ("ftyp" at offset 4)
  if (
    headerBytes.length >= 8 &&
    headerBytes[4] === 0x66 &&
    headerBytes[5] === 0x74 &&
    headerBytes[6] === 0x79 &&
    headerBytes[7] === 0x70
  ) {
    return "AUDIO";
  }

  // OggS / fLaC / RIFF WAV
  if (
    (headerBytes[0] === 0x4f && headerBytes[1] === 0x67 && headerBytes[2] === 0x67 && headerBytes[3] === 0x53) ||
    (headerBytes[0] === 0x66 && headerBytes[1] === 0x4c && headerBytes[2] === 0x61 && headerBytes[3] === 0x43) ||
    (headerBytes[0] === 0x52 && headerBytes[1] === 0x49 && headerBytes[2] === 0x46 && headerBytes[3] === 0x46)
  ) {
    return "AUDIO";
  }

  // JPEG / PNG
  if (
    (headerBytes[0] === 0xff && headerBytes[1] === 0xd8 && headerBytes[2] === 0xff) ||
    (headerBytes[0] === 0x89 && headerBytes[1] === 0x50 && headerBytes[2] === 0x4e && headerBytes[3] === 0x47)
  ) {
    return "IMAGE";
  }

  // Fallback by extension for small text/synthetic test files when magic bytes differ
  if (lower.endsWith(".epub")) return "CORRUPTED";
  if (lower.endsWith(".pdf")) return "CORRUPTED";
  if (/\.(mp3|m4a|m4b|aac|wav|flac|ogg|opus)$/.test(lower)) return "AUDIO";
  if (/\.(png|jpg|jpeg|webp)$/.test(lower)) return "IMAGE";
  if (/\.(json|csv|opf|nfo|txt)$/.test(lower)) return "METADATA";
  return "UNSUPPORTED";
}

export function normalizeWorkKey(rawName: string): string {
  return rawName
    .toLowerCase()
    .replace(/\.[a-z0-9]{2,5}$/i, "")
    .replace(/\b(audiobook|unabridged|abridged|epub|pdf|retail|v\d+|part\s*\d+|ch(apter)?\s*\d+|track\s*\d+|\d{1,3})\b/gi, " ")
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
    .replace(/\s+/g, "-");
}

export function parseBookIdentityFromPath(relativePath: string): {
  titleGuess: string;
  authorGuess: string;
  seriesGuess?: string;
  chapterOrder?: number;
  suggestedShelf?: string;
  groupedBookKey: string;
} {
  const parts = relativePath.replace(/\\/g, "/").split("/").filter(Boolean);
  const fileName = parts[parts.length - 1] || relativePath;
  const parentFolder = parts.length >= 2 ? parts[parts.length - 2] : "";
  const grandparentFolder = parts.length >= 3 ? parts[parts.length - 3] : "";

  const base = fileName.replace(/\.[a-z0-9]{2,5}$/i, "").replace(/[_]+/g, " ").trim();
  const chapterMatch = base.match(/(?:chapter|ch|part|track|disc)\s*0*(\d+)|\b0*(\d{1,3})\b/i);
  const chapterOrder = chapterMatch ? Number(chapterMatch[1] || chapterMatch[2]) : undefined;

  // If file is "Chapter 01.mp3" inside "Fourth Wing Audiobook/", use parent folder as book identity
  const isGenericChapterName = /^(chapter|ch|part|track|audio|disc)?[\s_-]*\d+$/i.test(base);
  const sourceTitle = isGenericChapterName && parentFolder ? parentFolder : base;

  const cleanSource = sourceTitle
    .replace(/\b(audiobook|unabridged|epub|pdf|ebook)\b/gi, "")
    .replace(/\[.*?\]|\(.*?\)/g, "")
    .trim();

  let titleGuess = cleanSource;
  let authorGuess = "Unknown Author";
  if (cleanSource.includes(" - ")) {
    const [a, b] = cleanSource.split(" - ").map((s) => s.trim());
    if (a && b) {
      authorGuess = a;
      titleGuess = b;
    }
  } else if (/ by /i.test(cleanSource)) {
    const [t, a] = cleanSource.split(/ by /i).map((s) => s.trim());
    if (t && a) {
      titleGuess = t;
      authorGuess = a;
    }
  }

  const suggestedShelf =
    isGenericChapterName && grandparentFolder
      ? grandparentFolder
      : parentFolder && !/audiobook/i.test(parentFolder)
        ? parentFolder
        : undefined;

  const groupedBookKey = normalizeWorkKey(titleGuess || sourceTitle);
  return {
    titleGuess: titleGuess || "Untitled Discovery",
    authorGuess,
    chapterOrder,
    suggestedShelf,
    groupedBookKey,
  };
}

export interface GroupedScannedBook {
  groupKey: string;
  title: string;
  author: string;
  suggestedShelf?: string;
  ebookItems: FolderScanItem[];
  audioItems: FolderScanItem[];
  imageItems: FolderScanItem[];
  duplicateOfBookId?: string;
  selected: boolean;
}

export function groupScanItems(
  items: FolderScanItem[],
  existingLibrary: PersonalBook[]
): {
  groups: GroupedScannedBook[];
  unsupported: FolderScanItem[];
  corrupted: FolderScanItem[];
} {
  const groupsMap = new Map<string, GroupedScannedBook>();
  const unsupported: FolderScanItem[] = [];
  const corrupted: FolderScanItem[] = [];

  for (const item of items) {
    if (item.detectedType === "CORRUPTED") {
      corrupted.push(item);
      continue;
    }
    if (item.detectedType === "UNSUPPORTED" || item.detectedType === "METADATA") {
      unsupported.push(item);
      continue;
    }

    const dup = existingLibrary.find(
      (b) =>
        b.readingStatus !== "REMOVED" &&
        (b.attachments.some((a) => a.sha256 === item.sha256) ||
          normalizeWorkKey(b.title) === item.groupedBookKey)
    );

    const existingGroup = groupsMap.get(item.groupedBookKey);
    if (!existingGroup) {
      groupsMap.set(item.groupedBookKey, {
        groupKey: item.groupedBookKey,
        title: item.titleGuess,
        author: item.authorGuess,
        suggestedShelf: item.suggestedShelf,
        ebookItems: item.detectedType === "EPUB" || item.detectedType === "PDF" ? [item] : [],
        audioItems: item.detectedType === "AUDIO" ? [item] : [],
        imageItems: item.detectedType === "IMAGE" ? [item] : [],
        duplicateOfBookId: dup?.id || item.duplicateOfBookId,
        selected: item.selected && !dup,
      });
    } else {
      if (item.detectedType === "EPUB" || item.detectedType === "PDF") existingGroup.ebookItems.push(item);
      if (item.detectedType === "AUDIO") existingGroup.audioItems.push(item);
      if (item.detectedType === "IMAGE") existingGroup.imageItems.push(item);
      if (dup && !existingGroup.duplicateOfBookId) existingGroup.duplicateOfBookId = dup.id;
    }
  }

  for (const grp of groupsMap.values()) {
    grp.audioItems.sort((a, b) => (a.chapterOrder ?? 999) - (b.chapterOrder ?? 999) || a.fileName.localeCompare(b.fileName));
  }

  return {
    groups: Array.from(groupsMap.values()),
    unsupported,
    corrupted,
  };
}
