import {
  detectFileTypeFromBytes,
  parseBookIdentityFromPath,
  sha256Hex,
} from "../core/folderScanner";
import type { FolderScanItem } from "../models/types";

export interface ScanProgressUpdate {
  processed: number;
  totalKnown: number | null;
  currentPath: string;
}

async function inspectBrowserFile(file: File, relativePath: string): Promise<FolderScanItem> {
  const headerSlice = await file.slice(0, 64).arrayBuffer();
  const headerBytes = new Uint8Array(headerSlice);
  const detectedType = detectFileTypeFromBytes(file.name, headerBytes);

  // Hash up to first 1MB for fast deterministic fingerprinting without reading huge audio blobs repeatedly
  const hashSlice = await file.slice(0, Math.min(file.size, 1024 * 1024)).arrayBuffer();
  const sha256 = await sha256Hex(hashSlice);
  const identity = parseBookIdentityFromPath(relativePath || file.name);

  return {
    id: `scan-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
    relativePath: relativePath || file.name,
    fileName: file.name,
    detectedType,
    sizeBytes: file.size,
    sha256,
    groupedBookKey: identity.groupedBookKey,
    titleGuess: identity.titleGuess,
    authorGuess: identity.authorGuess,
    seriesGuess: identity.seriesGuess,
    chapterOrder: identity.chapterOrder,
    suggestedShelf: identity.suggestedShelf,
    selected: detectedType === "EPUB" || detectedType === "PDF" || detectedType === "AUDIO",
    importMode: "attach_files",
    confidence: detectedType === "UNSUPPORTED" || detectedType === "CORRUPTED" ? 0.2 : 0.88,
    fileHandle: file,
  };
}

export async function pickAndScanAuthorizedFolder(
  options: { includeSubfolders: boolean },
  onProgress: (upd: ScanProgressUpdate) => void
): Promise<{ folderName: string; items: FolderScanItem[]; method: "fs_access" | "webkitdirectory" }> {
  const win = window as unknown as {
    showDirectoryPicker?: () => Promise<FileSystemDirectoryHandle>;
  };

  if (typeof win.showDirectoryPicker === "function") {
    const dirHandle = await win.showDirectoryPicker();
    const collected: Array<{ file: File; path: string }> = [];

    const walk = async (handle: FileSystemDirectoryHandle, prefix: string) => {
      const iterable = handle as unknown as {
        entries?: () => AsyncIterable<[string, FileSystemHandle]>;
      };
      if (!iterable.entries) return;
      for await (const [, entry] of iterable.entries()) {
        const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
        if (entry.kind === "file") {
          const file = await (entry as FileSystemFileHandle).getFile();
          collected.push({ file, path: rel });
        } else if (entry.kind === "directory" && options.includeSubfolders) {
          await walk(entry as FileSystemDirectoryHandle, rel);
        }
      }
    };

    await walk(dirHandle, "");
    const items: FolderScanItem[] = [];
    for (let i = 0; i < collected.length; i++) {
      const { file, path } = collected[i];
      onProgress({ processed: i + 1, totalKnown: collected.length, currentPath: path });
      items.push(await inspectBrowserFile(file, path));
    }
    return { folderName: dirHandle.name, items, method: "fs_access" };
  }

  throw new Error("DIRECT_PICKER_UNAVAILABLE");
}

export async function scanFileList(
  files: FileList | File[],
  onProgress: (upd: ScanProgressUpdate) => void
): Promise<{ folderName: string; items: FolderScanItem[] }> {
  const arr = Array.from(files);
  const items: FolderScanItem[] = [];
  const firstRel = (arr[0] as File & { webkitRelativePath?: string })?.webkitRelativePath || "";
  const folderName = firstRel.split("/")[0] || "Selected Files";

  for (let i = 0; i < arr.length; i++) {
    const file = arr[i];
    const rel = (file as File & { webkitRelativePath?: string }).webkitRelativePath || file.name;
    onProgress({ processed: i + 1, totalKnown: arr.length, currentPath: rel });
    items.push(await inspectBrowserFile(file, rel));
  }
  return { folderName, items };
}
