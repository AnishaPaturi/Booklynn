import JSZip from "jszip";
import type { EpubChapter } from "../models/types";

export interface ParsedEbookResult {
  format: "EPUB" | "PDF" | "TXT";
  title: string;
  author: string;
  language: string;
  publisher?: string;
  isbn?: string;
  description?: string;
  chapters: EpubChapter[];
  totalPagesEstimate: number;
  encrypted?: boolean;
  warnings: string[];
}

export function validateIsbn(raw: string): { valid: boolean; normalized: string } {
  const clean = raw.replace(/[^0-9Xx]/g, "").toUpperCase();
  if (clean.length === 10) {
    let sum = 0;
    for (let i = 0; i < 9; i++) {
      if (!/\d/.test(clean[i])) return { valid: false, normalized: clean };
      sum += Number(clean[i]) * (10 - i);
    }
    const last = clean[9] === "X" ? 10 : Number(clean[9]);
    if (Number.isNaN(last)) return { valid: false, normalized: clean };
    sum += last;
    return { valid: sum % 11 === 0, normalized: clean };
  }
  if (clean.length === 13) {
    if (!/^\d{13}$/.test(clean)) return { valid: false, normalized: clean };
    let sum = 0;
    for (let i = 0; i < 12; i++) {
      sum += Number(clean[i]) * (i % 2 === 0 ? 1 : 3);
    }
    const check = (10 - (sum % 10)) % 10;
    return { valid: check === Number(clean[12]), normalized: clean };
  }
  return { valid: false, normalized: clean };
}

function stripHtmlToText(html: string): string {
  return html
    .replace(/<style[\s\S]*?<\/style>/gi, " ")
    .replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<\/(p|div|h1|h2|h3|h4|li|br)>/gi, "\n")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/[ \t]+/g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export async function parseEbookBuffer(fileName: string, buffer: ArrayBuffer): Promise<ParsedEbookResult> {
  const lower = fileName.toLowerCase();
  if (lower.endsWith(".txt")) {
    const text = new TextDecoder().decode(buffer);
    const chunks = text.split(/\n{2,}(?=Chapter\s+\w+)/i).filter((c) => c.trim().length > 0);
    let offset = 0;
    const chapters: EpubChapter[] = (chunks.length ? chunks : [text]).map((chunk, idx) => {
      const firstLine = chunk.split("\n")[0]?.trim() || `Section ${idx + 1}`;
      const ch: EpubChapter = {
        index: idx,
        id: `txt-${idx}`,
        title: firstLine.slice(0, 64),
        href: `section-${idx + 1}.txt`,
        text: chunk.trim(),
        wordCount: chunk.trim().split(/\s+/).filter(Boolean).length,
        startCharOffset: offset,
      };
      offset += ch.text.length;
      return ch;
    });
    const totalWords = chapters.reduce((s, c) => s + c.wordCount, 0);
    return {
      format: "TXT",
      title: fileName.replace(/\.txt$/i, "").replace(/[_-]+/g, " "),
      author: "Unknown Author",
      language: "English",
      chapters,
      totalPagesEstimate: Math.max(1, Math.ceil(totalWords / 275)),
      warnings: [],
    };
  }

  if (lower.endsWith(".pdf")) {
    const raw = new TextDecoder("latin1").decode(buffer.slice(0, Math.min(buffer.byteLength, 400000)));
    if (!raw.startsWith("%PDF-")) {
      throw new Error("Invalid PDF header; file may be corrupted.");
    }
    const encrypted = /\/Encrypt\b/.test(raw);
    const pageMatches = raw.match(/\/Type\s*\/Page\b/g);
    const pageCount = Math.max(1, pageMatches ? pageMatches.length : 1);
    // Extract readable parenthesized PDF text literals conservatively
    const textRuns = Array.from(raw.matchAll(/\(([^()\\]{4,180})\)\s*Tj/g))
      .map((m) => m[1].replace(/[^\x20-\x7E]/g, " ").trim())
      .filter(Boolean);
    const extractedText =
      textRuns.length > 0
        ? textRuns.join("\n\n")
        : encrypted
          ? "This PDF is password-protected. Enter the document password or view original layout pages where supported."
          : "PDF layout loaded. This document contains embedded/vector pages ready for original-layout reading.";
    return {
      format: "PDF",
      title: fileName.replace(/\.pdf$/i, "").replace(/[_-]+/g, " "),
      author: "Unknown Author",
      language: "English",
      encrypted,
      chapters: [
        {
          index: 0,
          id: "pdf-1",
          title: "PDF Document Content",
          href: "page-1.pdf",
          text: extractedText,
          wordCount: extractedText.split(/\s+/).length,
          startCharOffset: 0,
        },
      ],
      totalPagesEstimate: pageCount,
      warnings: encrypted ? ["Password-protected PDF detected."] : [],
    };
  }

  // Real DRM-free EPUB extraction via JSZip
  const zip = await JSZip.loadAsync(buffer);
  const encryptionFile = zip.file("META-INF/encryption.xml");
  if (encryptionFile) {
    const encXml = await encryptionFile.async("string");
    if (/CipherData|EncryptedKey/i.test(encXml) && !/Font/i.test(encXml)) {
      throw new Error("DRM-encrypted EPUB detected. Booklynn never bypasses DRM.");
    }
  }

  const containerXml = await zip.file("META-INF/container.xml")?.async("string");
  const rootPathMatch = containerXml?.match(/full-path=["']([^"']+)["']/i);
  const opfPath = rootPathMatch?.[1] || Object.keys(zip.files).find((k) => k.endsWith(".opf")) || "";
  const opfXml = opfPath ? await zip.file(opfPath)?.async("string") : undefined;

  const opfDir = opfPath.includes("/") ? opfPath.slice(0, opfPath.lastIndexOf("/") + 1) : "";
  const tagValue = (tag: string) => {
    const m = opfXml?.match(new RegExp(`<${tag}[^>]*>([\\s\\S]*?)<\\/${tag}>`, "i"));
    return m ? stripHtmlToText(m[1]) : "";
  };

  const title = tagValue("dc:title") || fileName.replace(/\.epub$/i, "").replace(/[_-]+/g, " ");
  const author = tagValue("dc:creator") || "Unknown Author";
  const language = tagValue("dc:language") || "English";
  const publisher = tagValue("dc:publisher") || undefined;
  const description = tagValue("dc:description") || undefined;
  const isbnMatch = opfXml?.match(/\b(97[89]\d{10}|\d{9}[\dX])\b/);

  // Parse manifest & spine
  const manifest = new Map<string, string>();
  if (opfXml) {
    for (const m of opfXml.matchAll(/<item\b([^>]+)>/gi)) {
      const attrs = m[1];
      const id = attrs.match(/id=["']([^"']+)["']/i)?.[1];
      const href = attrs.match(/href=["']([^"']+)["']/i)?.[1];
      if (id && href) manifest.set(id, decodeURIComponent(href));
    }
  }
  const spineHrefs: string[] = [];
  if (opfXml) {
    for (const m of opfXml.matchAll(/<itemref\b[^>]*idref=["']([^"']+)["'][^>]*>/gi)) {
      const href = manifest.get(m[1]);
      if (href) spineHrefs.push(opfDir + href);
    }
  }
  if (spineHrefs.length === 0) {
    spineHrefs.push(
      ...Object.keys(zip.files)
        .filter((f) => /\.(xhtml|html|htm)$/i.test(f))
        .sort()
    );
  }

  const chapters: EpubChapter[] = [];
  let charOffset = 0;
  for (let i = 0; i < Math.min(spineHrefs.length, 40); i++) {
    const path = spineHrefs[i];
    const file = zip.file(path);
    if (!file) continue;
    const html = await file.async("string");
    const headingMatch = html.match(/<h[1-3][^>]*>([\s\S]*?)<\/h[1-3]>/i);
    const cleanText = stripHtmlToText(html);
    if (cleanText.length < 10) continue;
    const chTitle = headingMatch ? stripHtmlToText(headingMatch[1]).slice(0, 72) : `Chapter ${chapters.length + 1}`;
    chapters.push({
      index: chapters.length,
      id: `epub-ch-${chapters.length}`,
      title: chTitle || `Chapter ${chapters.length + 1}`,
      href: path,
      text: cleanText,
      wordCount: cleanText.split(/\s+/).filter(Boolean).length,
      startCharOffset: charOffset,
    });
    charOffset += cleanText.length;
  }

  const totalWords = chapters.reduce((s, c) => s + c.wordCount, 0);
  return {
    format: "EPUB",
    title,
    author,
    language,
    publisher,
    isbn: isbnMatch?.[1],
    description,
    chapters: chapters.length
      ? chapters
      : [
          {
            index: 0,
            id: "epub-empty",
            title: "Imported EPUB",
            href: "index.xhtml",
            text: "EPUB metadata parsed successfully.",
            wordCount: 5,
            startCharOffset: 0,
          },
        ],
    totalPagesEstimate: Math.max(1, Math.ceil(totalWords / 275)),
    warnings: chapters.length === 0 ? ["No readable XHTML spine sections were found."] : [],
  };
}
