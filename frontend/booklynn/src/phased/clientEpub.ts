import JSZip from "jszip";
import type { EbookChapter, EbookManifest, EbookTocItem } from "./types";

function normalizePath(base: string, rel: string) {
  if (rel.startsWith("/")) rel = rel.slice(1);
  const idx = base.lastIndexOf("/");
  const combined = (idx >= 0 ? base.slice(0, idx + 1) : "") + rel;
  const out: string[] = [];
  for (const seg of combined.replaceAll("\\", "/").split("/")) {
    if (!seg || seg === ".") continue;
    if (seg === "..") out.pop();
    else out.push(seg);
  }
  return out.join("/");
}

function htmlToPlain(html: string) {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, "")
    .replace(/<style[\s\S]*?<\/style>/gi, "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|h1|h2|h3|h4|h5|h6|li|tr|blockquote)>/gi, "\n\n")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&mdash;/g, "—")
    .replace(/&ndash;/g, "–")
    .replace(/[ \t]+/g, " ")
    .replace(/ ?\n ?/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export async function parseEpubBytesOffline(
  bytes: ArrayBuffer | Uint8Array,
  bookId: string,
  fileId: string,
  fallbackTitle: string,
  fallbackAuthor: string,
): Promise<EbookManifest> {
  const zip = await JSZip.loadAsync(bytes);
  if (zip.file("META-INF/rights.xml")) {
    return {
      bookId,
      fileId,
      format: "EPUB",
      title: fallbackTitle,
      author: fallbackAuthor,
      language: "en",
      rtl: false,
      fixedLayout: false,
      drmProtected: true,
      passwordRequired: false,
      hasTextLayer: false,
      totalChapters: 0,
      totalPages: 0,
      totalWords: 0,
      toc: [],
      chapters: [],
      notice: "This EPUB is DRM-encrypted. Booklynn supports DRM-free EPUB files only.",
    };
  }
  const containerEntry = zip.file("META-INF/container.xml");
  let opfPath = "";
  if (containerEntry) {
    const containerXml = await containerEntry.async("string");
    const m = containerXml.match(/full-path=["']([^"']+)["']/i);
    if (m) opfPath = m[1];
  }
  if (!opfPath) {
    const opfFile = Object.keys(zip.files).find((n) => n.toLowerCase().endsWith(".opf"));
    if (opfFile) opfPath = opfFile;
  }
  if (!opfPath || !zip.file(opfPath)) {
    throw Error("Invalid EPUB: missing OPF manifest.");
  }
  const opfXml = await zip.file(opfPath)!.async("string");
  const titleMatch = opfXml.match(/<dc:title[^>]*>([\s\S]*?)<\/dc:title>/i);
  const authorMatch = opfXml.match(/<dc:creator[^>]*>([\s\S]*?)<\/dc:creator>/i);
  const langMatch = opfXml.match(/<dc:language[^>]*>([\s\S]*?)<\/dc:language>/i);
  const rtl =
    /page-progression-direction=["']rtl["']/i.test(opfXml) ||
    /^(ar|he|fa|ur)/i.test(langMatch?.[1]?.trim() || "");
  const fixedLayout = /rendition:layout[^>]*>\s*pre-paginated/i.test(opfXml);

  const itemMap = new Map<string, string>();
  const itemRegex = /<item\b([^>]+)>/gi;
  let im: RegExpExecArray | null;
  while ((im = itemRegex.exec(opfXml)) !== null) {
    const attrs = im[1];
    const id = attrs.match(/\bid=["']([^"']+)["']/i)?.[1];
    const href = attrs.match(/\bhref=["']([^"']+)["']/i)?.[1];
    if (id && href) itemMap.set(id, decodeURIComponent(href));
  }

  const spineHrefs: string[] = [];
  const itemRefRegex = /<itemref\b[^>]*idref=["']([^"']+)["'][^>]*>/gi;
  let ir: RegExpExecArray | null;
  while ((ir = itemRefRegex.exec(opfXml)) !== null) {
    const href = itemMap.get(ir[1]);
    if (href) spineHrefs.push(normalizePath(opfPath, href));
  }

  const chapters: EbookChapter[] = [];
  const toc: EbookTocItem[] = [];
  let totalWords = 0;

  for (let i = 0; i < spineHrefs.length; i++) {
    const path = spineHrefs[i];
    const entry = zip.file(path);
    if (!entry) continue;
    const html = await entry.async("string");
    const bodyMatch = html.match(/<body[^>]*>([\s\S]*?)<\/body>/i);
    const body = bodyMatch ? bodyMatch[1] : html;
    const plain = htmlToPlain(body);
    const words = plain ? plain.split(/\s+/).length : 0;
    totalWords += words;
    const hMatch = html.match(/<h[1-3][^>]*>([\s\S]*?)<\/h[1-3]>/i);
    const tMatch = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
    const chapterTitle =
      (hMatch ? htmlToPlain(hMatch[1]) : "") ||
      (tMatch ? htmlToPlain(tMatch[1]) : "") ||
      `Chapter ${i + 1}`;
    chapters.push({
      index: i,
      id: `ch-${i}`,
      title: chapterTitle.slice(0, 120),
      href: path,
      htmlContent: body.replace(/<script[\s\S]*?<\/script>/gi, ""),
      plainText: plain,
      wordCount: words,
      rtl: rtl || /dir=["']rtl["']/i.test(html),
    });
    toc.push({
      title: chapterTitle.slice(0, 120),
      href: path,
      chapterIndex: i,
      pageNumber: 0,
      level: 1,
    });
  }

  return {
    bookId,
    fileId,
    format: "EPUB",
    title: titleMatch?.[1]?.trim() || fallbackTitle,
    author: authorMatch?.[1]?.trim() || fallbackAuthor,
    language: langMatch?.[1]?.trim() || "en",
    rtl,
    fixedLayout,
    drmProtected: false,
    passwordRequired: false,
    hasTextLayer: true,
    totalChapters: chapters.length,
    totalPages: Math.max(1, Math.ceil(totalWords / 275)),
    totalWords,
    toc,
    chapters,
  };
}
