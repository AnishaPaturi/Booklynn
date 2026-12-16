import type {
  BookshelfRecord,
  PersonalBook,
  ShelfBookPlacement,
  SmartShelfRule,
} from "../models/types";

export type ShelfSortKey =
  | "colour"
  | "height"
  | "thickness"
  | "title"
  | "author"
  | "series"
  | "genre"
  | "status"
  | "date_added"
  | "completion_date"
  | "rating";

export function hexToHsl(hex: string): { h: number; s: number; l: number } {
  const clean = hex.replace("#", "");
  const num = parseInt(clean.length === 3 ? clean.split("").map((c) => c + c).join("") : clean, 16);
  const r = ((num >> 16) & 255) / 255;
  const g = ((num >> 8) & 255) / 255;
  const b = (num & 255) / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  let h = 0;
  let s = 0;
  const l = (max + min) / 2;
  if (max !== min) {
    const d = max - min;
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    switch (max) {
      case r:
        h = (g - b) / d + (g < b ? 6 : 0);
        break;
      case g:
        h = (b - r) / d + 2;
        break;
      case b:
        h = (r - g) / d + 4;
        break;
    }
    h *= 60;
  }
  return { h: Math.round(h), s: Math.round(s * 100), l: Math.round(l * 100) };
}

export function evaluateSmartShelf(books: PersonalBook[], shelf: BookshelfRecord): PersonalBook[] {
  const active = books.filter((b) => b.readingStatus !== "REMOVED" && !b.removedAt);
  if (shelf.isSystemCollection && shelf.systemKind) {
    switch (shelf.systemKind) {
      case "CURRENTLY_READING":
        return active.filter((b) => b.readingStatus === "CURRENTLY_READING" || b.readingStatus === "CURRENTLY_LISTENING");
      case "TBR":
        return active.filter((b) => b.readingStatus === "TBR");
      case "COMPLETED":
        return active.filter((b) => b.readingStatus === "COMPLETED");
      case "DNF":
        return active.filter((b) => b.readingStatus === "DNF");
      case "FAVOURITES":
        return active.filter((b) => b.favorite);
    }
  }
  if (!shelf.isSmart || shelf.smartRules.length === 0) {
    const ids = new Set(shelf.placements.map((p) => p.bookId));
    return active.filter((b) => ids.has(b.id));
  }
  const matchRule = (b: PersonalBook, rule: SmartShelfRule): boolean => {
    const val = rule.value.trim().toLowerCase();
    switch (rule.field) {
      case "genre":
        return b.genres.some((g) => g.toLowerCase().includes(val));
      case "author":
        return b.author.toLowerCase().includes(val);
      case "series":
        return (b.series || "").toLowerCase().includes(val);
      case "status":
        return b.readingStatus.toLowerCase() === val;
      case "year":
        return (b.completedAt || b.publicationDate || "").startsWith(val);
      case "format":
        return b.attachments.some((a) => a.format.toLowerCase().includes(val));
      case "language":
        return b.language.toLowerCase().includes(val);
      case "tag":
        return b.tags.some((t) => t.toLowerCase().includes(val));
      case "rating":
        return b.rating >= Number(rule.value || 0);
    }
  };
  return active.filter((b) =>
    shelf.smartCombinator === "AND"
      ? shelf.smartRules.every((r) => matchRule(b, r))
      : shelf.smartRules.some((r) => matchRule(b, r))
  );
}

/**
 * Deterministic multi-level shelf layout & collision-free placement.
 * Preserves pinned books and explicit orientations; scales to unlimited books across levels.
 */
export function layoutShelfPlacements(
  shelf: BookshelfRecord,
  books: PersonalBook[],
  sortBy?: ShelfSortKey,
  descending = false,
  shuffleSeed?: number
): ShelfBookPlacement[] {
  const bookMap = new Map(books.map((b) => [b.id, b]));
  const existingMap = new Map(shelf.placements.map((p) => [p.bookId, p]));

  const presentBooks = shelf.placements
    .map((p) => bookMap.get(p.bookId))
    .filter((b): b is PersonalBook => !!b && b.readingStatus !== "REMOVED");

  const pinned = shelf.placements.filter((p) => p.pinned && bookMap.has(p.bookId));
  const pinnedIds = new Set(pinned.map((p) => p.bookId));

  let movable = presentBooks.filter((b) => !pinnedIds.has(b.id));

  if (shuffleSeed !== undefined) {
    // Deterministic Fisher-Yates shuffle with LCG seed
    let seed = shuffleSeed % 2147483647;
    if (seed <= 0) seed += 2147483646;
    const arr = [...movable];
    for (let i = arr.length - 1; i > 0; i--) {
      seed = (seed * 16807) % 2147483647;
      const j = seed % (i + 1);
      [arr[i], arr[j]] = [arr[j], arr[i]];
    }
    movable = arr;
  } else if (sortBy) {
    movable.sort((a, b) => {
      let cmp = 0;
      switch (sortBy) {
        case "colour": {
          // Sort by actual spine hue, then saturation, then lightness
          cmp = a.spineHue - b.spineHue || a.spineSaturation - b.spineSaturation || a.spineLightness - b.spineLightness;
          break;
        }
        case "height":
          cmp = a.heightMm - b.heightMm;
          break;
        case "thickness":
          cmp = a.thicknessMm - b.thicknessMm;
          break;
        case "title":
          cmp = a.title.localeCompare(b.title);
          break;
        case "author":
          cmp = a.author.localeCompare(b.author);
          break;
        case "series":
          cmp = (a.series || "zzz").localeCompare(b.series || "zzz") || (a.seriesNumber || 999) - (b.seriesNumber || 999);
          break;
        case "genre":
          cmp = (a.genres[0] || "zzz").localeCompare(b.genres[0] || "zzz");
          break;
        case "status":
          cmp = a.readingStatus.localeCompare(b.readingStatus);
          break;
        case "date_added":
          cmp = a.createdAt.localeCompare(b.createdAt);
          break;
        case "completion_date":
          cmp = (a.completedAt || "").localeCompare(b.completedAt || "");
          break;
        case "rating":
          cmp = a.rating - b.rating;
          break;
      }
      return descending ? -cmp : cmp;
    });
  }

  const levels = Math.max(1, shelf.levels);
  const usableWidth = Math.max(2.2, shelf.widthUnits - 0.55);
  const halfW = usableWidth / 2;

  // Reserve pinned spots per level
  const occupiedByLevel: Array<Array<{ start: number; end: number }>> = Array.from({ length: levels }, () => []);
  const result: ShelfBookPlacement[] = [];

  for (const pin of pinned) {
    const book = bookMap.get(pin.bookId)!;
    const width3D = bookWidthUnits(book, pin.orientation);
    const clampedLevel = Math.max(0, Math.min(levels - 1, pin.level));
    occupiedByLevel[clampedLevel].push({ start: pin.xOffset - width3D / 2, end: pin.xOffset + width3D / 2 });
    result.push({ ...pin, level: clampedLevel });
  }

  // Place movable books from top level downward without collisions
  let levelCursor = levels - 1;
  let xCursor = -halfW + 0.12;
  let slotCounter = 0;

  for (const book of movable) {
    const prev = existingMap.get(book.id);
    const orientation = prev?.orientation === "stacked" ? "upright" : prev?.orientation || "upright";
    const width3D = bookWidthUnits(book, orientation);

    let placed = false;
    let attempts = 0;
    while (!placed && attempts < levels * 40) {
      if (xCursor + width3D > halfW - 0.1) {
        levelCursor = levelCursor > 0 ? levelCursor - 1 : levels - 1;
        xCursor = -halfW + 0.12;
        slotCounter = 0;
        attempts++;
        continue;
      }
      const center = Number((xCursor + width3D / 2).toFixed(3));
      const collides = occupiedByLevel[levelCursor].some(
        (span) => center - width3D / 2 < span.end + 0.025 && center + width3D / 2 > span.start - 0.025
      );
      if (!collides) {
        occupiedByLevel[levelCursor].push({ start: center - width3D / 2, end: center + width3D / 2 });
        result.push({
          bookId: book.id,
          level: levelCursor,
          slotIndex: slotCounter++,
          xOffset: center,
          orientation,
          pinned: false,
        });
        xCursor += width3D + 0.04;
        placed = true;
      } else {
        xCursor += 0.12;
      }
      attempts++;
    }
    if (!placed) {
      // Fallback valid slot on bottom level with auto spacing
      result.push({
        bookId: book.id,
        level: 0,
        slotIndex: slotCounter++,
        xOffset: Number((-halfW + 0.2 + (slotCounter % 8) * 0.28).toFixed(3)),
        orientation: "upright",
      });
    }
  }

  return result;
}

export function bookWidthUnits(book: PersonalBook, orientation: ShelfBookPlacement["orientation"]): number {
  if (orientation === "front_facing") return 0.56;
  if (orientation === "stacked") return 0.58;
  return Math.max(0.11, Math.min(0.32, (book.thicknessMm || 32) / 170));
}

export function validateShelfPlacement(
  shelf: BookshelfRecord,
  candidate: ShelfBookPlacement,
  books: PersonalBook[]
): { valid: boolean; reason?: string } {
  if (candidate.level < 0 || candidate.level >= shelf.levels) {
    return { valid: false, reason: "Invalid shelf level." };
  }
  const halfW = Math.max(1.0, shelf.widthUnits / 2 - 0.18);
  const book = books.find((b) => b.id === candidate.bookId);
  const width3D = book ? bookWidthUnits(book, candidate.orientation) : 0.18;
  if (candidate.xOffset - width3D / 2 < -halfW || candidate.xOffset + width3D / 2 > halfW) {
    return { valid: false, reason: "Book extends beyond shelf board edge." };
  }
  for (const other of shelf.placements) {
    if (other.bookId === candidate.bookId || other.level !== candidate.level) continue;
    if (candidate.orientation === "stacked" && other.orientation === "stacked" && Math.abs(other.xOffset - candidate.xOffset) < 0.08) {
      continue; // valid horizontal stack
    }
    const otherBook = books.find((b) => b.id === other.bookId);
    const otherW = otherBook ? bookWidthUnits(otherBook, other.orientation) : 0.18;
    if (Math.abs(candidate.xOffset - other.xOffset) < (width3D + otherW) / 2 - 0.01) {
      return { valid: false, reason: `Collides with ${otherBook?.title || "another book"}.` };
    }
  }
  return { valid: true };
}
