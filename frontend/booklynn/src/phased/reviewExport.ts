import { Platform, Share } from "react-native";
import * as Print from "expo-print";
import * as Sharing from "expo-sharing";
import { api } from "../api";
import type { Book } from "../library/model";
import { binding } from "../library/Volume";
import type {
  IllustratedReviewDesign,
  IllustratedReviewDocument,
  ReviewSectionId,
} from "./types";

export type PagePaperSize = "A4" | "LETTER";

function wrapTextLines(
  ctx: CanvasRenderingContext2D,
  text: string,
  maxWidth: number,
): string[] {
  const lines: string[] = [];
  for (const para of text.split(/\n/)) {
    if (!para.trim()) {
      lines.push("");
      continue;
    }
    const words = para.split(/\s+/);
    let current = "";
    for (const w of words) {
      const candidate = current ? `${current} ${w}` : w;
      if (ctx.measureText(candidate).width > maxWidth && current) {
        lines.push(current);
        current = w;
      } else {
        current = candidate;
      }
    }
    if (current) lines.push(current);
  }
  return lines;
}

async function loadCoverImageForCanvas(
  book: Book,
  token: string,
): Promise<HTMLImageElement | null> {
  if (Platform.OS !== "web" || typeof Image === "undefined") return null;
  let src = "";
  if (book.hasCover) {
    try {
      const blob = await api<Blob>(`/books/${book.id}/cover`, token, undefined, undefined, true);
      src = URL.createObjectURL(blob);
    } catch {}
  } else if (/^\d+$/.test(book.details.cover || "")) {
    src = `https://covers.openlibrary.org/b/id/${book.details.cover}-M.jpg`;
  }
  if (!src) return null;
  return new Promise((resolve) => {
    const img = new window.Image();
    img.crossOrigin = "anonymous";
    img.onload = () => {
      if (src.startsWith("blob:")) URL.revokeObjectURL(src);
      resolve(img);
    };
    img.onerror = () => {
      if (src.startsWith("blob:")) URL.revokeObjectURL(src);
      resolve(null);
    };
    img.src = src;
  });
}

function drawMotifOnCanvas(
  ctx: CanvasRenderingContext2D,
  motif: string,
  x: number,
  y: number,
  size: number,
  rotDeg: number,
  opacity: number,
  color: string,
) {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate((rotDeg * Math.PI) / 180);
  ctx.globalAlpha = opacity;
  ctx.fillStyle = color;
  ctx.strokeStyle = color;
  ctx.lineWidth = Math.max(2, size * 0.05);

  const r = size / 2;
  if (motif === "heart") {
    ctx.beginPath();
    ctx.moveTo(0, r * 0.65);
    ctx.bezierCurveTo(-r * 1.1, 0, -r * 0.9, -r * 0.85, 0, -r * 0.25);
    ctx.bezierCurveTo(r * 0.9, -r * 0.85, r * 1.1, 0, 0, r * 0.65);
    ctx.fill();
  } else if (motif === "wax_seal") {
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.85, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = "#FBF8F3";
    ctx.setLineDash([4, 3]);
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.62, 0, Math.PI * 2);
    ctx.stroke();
  } else if (motif === "brush_stroke") {
    ctx.beginPath();
    ctx.ellipse(0, 0, r * 1.4, r * 0.32, 0, 0, Math.PI * 2);
    ctx.fill();
  } else if (motif === "celestial_stars" || motif === "crescent_moon") {
    ctx.beginPath();
    for (let i = 0; i < 8; i++) {
      const rad = i % 2 === 0 ? r * 0.85 : r * 0.28;
      const a = (i * Math.PI) / 4;
      if (i === 0) ctx.moveTo(Math.cos(a) * rad, Math.sin(a) * rad);
      else ctx.lineTo(Math.cos(a) * rad, Math.sin(a) * rad);
    }
    ctx.closePath();
    ctx.fill();
  } else if (motif === "atom") {
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.14, 0, Math.PI * 2);
    ctx.fill();
    for (let a = 0; a < 3; a++) {
      ctx.save();
      ctx.rotate((a * Math.PI) / 3);
      ctx.beginPath();
      ctx.ellipse(0, 0, r * 0.85, r * 0.34, 0, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();
    }
  } else {
    // Botanical / emblem / dragon / flask / flourish clean stylized vector stamp
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.55, 0, Math.PI * 2);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(-r * 0.4, 0);
    ctx.quadraticCurveTo(0, -r * 0.65, r * 0.4, 0);
    ctx.quadraticCurveTo(0, r * 0.65, -r * 0.4, 0);
    ctx.fill();
  }
  ctx.restore();
}

/**
 * Renders the structured illustrated review directly onto a print-resolution Canvas (1654×2339 A4 / 1650×2135 Letter).
 * Never includes editor handles, toolbars, or app chrome.
 */
export async function renderReviewToCanvas(params: {
  book: Book;
  token: string;
  doc: IllustratedReviewDocument;
  design: IllustratedReviewDesign;
  paperSize?: PagePaperSize;
  hidePrivateDates?: boolean;
}): Promise<HTMLCanvasElement> {
  const { book, token, doc, design, paperSize = "A4", hidePrivateDates = false } = params;
  const W = paperSize === "LETTER" ? 1650 : 1654;
  const H = paperSize === "LETTER" ? 2135 : 2339;
  const S = W / 680;
  const pal = design.palette;

  const canvas = document.createElement("canvas");
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext("2d")!;

  // Background
  ctx.fillStyle = pal.bg;
  ctx.fillRect(0, 0, W, H);
  ctx.strokeStyle = pal.meta;
  ctx.lineWidth = 3;
  ctx.strokeRect(18, 18, W - 36, H - 36);

  if (design.paperTexture === "notebook_ruled") {
    ctx.strokeStyle = pal.accent + "22";
    ctx.lineWidth = 2;
    for (let y = 90; y < H - 40; y += Math.round(32 * S)) {
      ctx.beginPath();
      ctx.moveTo(20, y);
      ctx.lineTo(W - 20, y);
      ctx.stroke();
    }
    ctx.strokeStyle = pal.secondary + "55";
    ctx.beginPath();
    ctx.moveTo(Math.round(38 * S), 20);
    ctx.lineTo(Math.round(38 * S), H - 20);
    ctx.stroke();
  }

  // Decorations behind text
  for (const dec of design.decorations) {
    drawMotifOnCanvas(
      ctx,
      dec.motif,
      (dec.x / 100) * W,
      (dec.y / 100) * H,
      44 * S * dec.scale,
      dec.rotation,
      dec.opacity * 0.72,
      dec.color,
    );
  }

  // Header brush stroke & Title
  ctx.save();
  ctx.fillStyle = pal.brushStroke + "99";
  ctx.beginPath();
  ctx.roundRect(W * 0.22, 42 * S, W * 0.56, 46 * S, 16 * S);
  ctx.fill();
  ctx.restore();

  ctx.fillStyle = pal.ink;
  ctx.textAlign = "center";
  ctx.font = `bold ${Math.round(30 * design.typography.headingScale * S)}px Georgia, serif`;
  ctx.fillText(doc.titleHeading || "BOOK REVIEW", W / 2, 74 * S);

  ctx.fillStyle = pal.accent;
  ctx.font = `italic ${Math.round(17 * S)}px Georgia, serif`;
  ctx.fillText(`${doc.bookTitle} — ${doc.authorName}`, W / 2, 102 * S);

  // Hero Row: 2.5D Book Cover + Metadata + Quote
  const pad = 28 * S;
  const coverW = Math.round(134 * design.coverScale * S);
  const coverH = Math.round(coverW * 1.48);
  const coverX = pad + 8 * S;
  const coverY = 122 * S;

  // Cast shadow & page edge block
  ctx.fillStyle = "#18120F33";
  ctx.fillRect(coverX + 10 * S, coverY + 10 * S, coverW, coverH);
  ctx.fillStyle = "#E8DAC0";
  ctx.fillRect(coverX + 6 * S, coverY + 6 * S, coverW, coverH);

  const coverImg = await loadCoverImageForCanvas(book, token);
  if (coverImg) {
    ctx.drawImage(coverImg, coverX, coverY, coverW, coverH);
  } else {
    ctx.fillStyle = binding(book.id || book.title);
    ctx.fillRect(coverX, coverY, coverW, coverH);
    ctx.strokeStyle = "#C29B47";
    ctx.lineWidth = 3;
    ctx.strokeRect(coverX + 10, coverY + 10, coverW - 20, coverH - 20);
    ctx.fillStyle = "#FEE3AD";
    ctx.textAlign = "center";
    ctx.font = `bold ${Math.round(16 * S)}px Georgia`;
    const tLines = wrapTextLines(ctx, doc.bookTitle, coverW - 24);
    tLines.slice(0, 4).forEach((ln, idx) => {
      ctx.fillText(ln, coverX + coverW / 2, coverY + 60 * S + idx * 22 * S);
    });
  }

  if (doc.ratingStars != null) {
    ctx.fillStyle = pal.accent;
    ctx.textAlign = "center";
    ctx.font = `${Math.round(18 * S)}px Georgia`;
    const full = Math.floor(doc.ratingStars);
    const starsStr = "★".repeat(full) + "☆".repeat(5 - full) + ` ${doc.ratingStars.toFixed(1)}`;
    ctx.fillText(starsStr, coverX + coverW / 2, coverY + coverH + 26 * S);
  }

  // Right Hero: About the Book + Featured Quote
  const rx = coverX + coverW + 24 * S;
  const rw = W - rx - pad;
  let ry = coverY;

  const metaPairs = [
    doc.genre ? `Genre: ${doc.genre}` : "",
    doc.pageCount ? `Length: ${doc.pageCount}` : "",
    doc.publicationDate ? `Published: ${doc.publicationDate}` : "",
    !hidePrivateDates && doc.startedAt ? `Started: ${doc.startedAt}` : "",
    !hidePrivateDates && doc.completedAt ? `Finished: ${doc.completedAt}` : "",
    !hidePrivateDates && doc.readingDuration ? `Read Time: ${doc.readingDuration}` : "",
  ].filter(Boolean);

  if (metaPairs.length) {
    ctx.fillStyle = pal.paper + "EE";
    ctx.fillRect(rx, ry, rw, 78 * S);
    ctx.strokeStyle = pal.accent + "44";
    ctx.lineWidth = 2;
    ctx.strokeRect(rx, ry, rw, 78 * S);
    ctx.fillStyle = pal.accent;
    ctx.textAlign = "left";
    ctx.font = `bold ${Math.round(13 * S)}px Georgia`;
    ctx.fillText("About the Book", rx + 12 * S, ry + 20 * S);
    ctx.fillStyle = pal.body;
    ctx.font = `${Math.round(11 * S)}px sans-serif`;
    const metaLines = wrapTextLines(ctx, metaPairs.join("  ·  "), rw - 24 * S);
    metaLines.slice(0, 3).forEach((ln, idx) => {
      ctx.fillText(ln, rx + 12 * S, ry + 40 * S + idx * 15 * S);
    });
    ry += 92 * S;
  }

  if (doc.featuredQuote) {
    ctx.font = `italic ${Math.round(13 * S)}px Georgia`;
    const qLines = wrapTextLines(ctx, `“${doc.featuredQuote.text}”`, rw - 28 * S).slice(0, 5);
    const qH = Math.max(66 * S, (qLines.length * 18 + 30) * S);
    ctx.fillStyle = pal.quoteBg;
    ctx.fillRect(rx, ry, rw, qH);
    ctx.fillStyle = pal.secondary;
    ctx.fillRect(rx, ry, 5 * S, qH);
    ctx.fillStyle = pal.ink;
    ctx.textAlign = "left";
    qLines.forEach((ln, idx) => {
      ctx.fillText(ln, rx + 14 * S, ry + 22 * S + idx * 18 * S);
    });
    ctx.fillStyle = pal.meta;
    ctx.font = `${Math.round(10 * S)}px monospace`;
    ctx.fillText(`— ${doc.featuredQuote.sourceLocation}`, rx + 14 * S, ry + qH - 10 * S);
  }

  // Two-column Editorial Sections
  const bodyTop = Math.max(coverY + coverH + 46 * S, ry + 130 * S);
  const colW = (W - pad * 2 - 18 * S) / 2;
  const visibleIds: ReviewSectionId[] = doc.sectionOrder.filter(
    (id) => doc.sections[id]?.visible && !!doc.sections[id]?.body?.trim(),
  );
  let colY = [bodyTop, bodyTop];

  visibleIds.forEach((id, idx) => {
    const col = idx % 2;
    const x = pad + col * (colW + 18 * S);
    const sec = doc.sections[id];
    ctx.font = `${Math.round(design.typography.bodySize * S)}px Georgia, serif`;
    const lines = wrapTextLines(ctx, sec.body, colW - 22 * S).slice(0, 12);
    const boxH = (36 + lines.length * 17) * S;
    if (colY[col] + boxH > H - 45 * S) return;

    ctx.fillStyle = pal.paper + "DD";
    ctx.fillRect(x, colY[col], colW, boxH);
    ctx.strokeStyle = pal.accent + "33";
    ctx.lineWidth = 1.5;
    ctx.strokeRect(x, colY[col], colW, boxH);

    ctx.fillStyle = pal.brushStroke + "88";
    ctx.fillRect(x + 10 * S, colY[col] + 8 * S, Math.min(colW - 20 * S, 190 * S), 22 * S);

    ctx.fillStyle = pal.ink;
    ctx.textAlign = "left";
    ctx.font = `bold ${Math.round(14 * design.typography.headingScale * S)}px Georgia`;
    ctx.fillText(sec.heading, x + 14 * S, colY[col] + 24 * S);

    ctx.fillStyle = pal.body;
    ctx.font = `${Math.round(design.typography.bodySize * S)}px Georgia`;
    lines.forEach((ln, li) => {
      ctx.fillText(ln, x + 12 * S, colY[col] + 44 * S + li * 17 * S);
    });

    colY[col] += boxH + 12 * S;
  });

  // Footer
  ctx.fillStyle = pal.meta;
  ctx.font = `${Math.round(9 * S)}px monospace`;
  ctx.textAlign = "left";
  ctx.fillText(`BOOKLYNN READING ARCHIVE · ${design.themeName.toUpperCase()}`, pad, H - 24 * S);
  return canvas;
}

/**
 * Wraps a JPEG byte array inside a standards-compliant single-page PDF 1.4 binary.
 */
function buildPdfFromJpeg(jpegBytes: Uint8Array, pageWidthPt: number, pageHeightPt: number, imgW: number, imgH: number): Uint8Array {
  const enc = new TextEncoder();
  const chunks: Uint8Array[] = [];
  const offsets: number[] = [0];
  let len = 0;

  const pushStr = (s: string) => {
    const b = enc.encode(s);
    chunks.push(b);
    len += b.length;
  };
  const pushBytes = (b: Uint8Array) => {
    chunks.push(b);
    len += b.length;
  };

  pushStr("%PDF-1.4\n%\xFF\xFF\xFF\xFF\n");

  const startObj = (num: number) => {
    offsets[num] = len;
    pushStr(`${num} 0 obj\n`);
  };

  startObj(1);
  pushStr("<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

  startObj(2);
  pushStr("<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n");

  startObj(3);
  pushStr(
    `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageWidthPt} ${pageHeightPt}] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n`,
  );

  startObj(4);
  pushStr(
    `<< /Type /XObject /Subtype /Image /Width ${imgW} /Height ${imgH} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpegBytes.length} >>\nstream\n`,
  );
  pushBytes(jpegBytes);
  pushStr("\nendstream\nendobj\n");

  const contentStream = `q\n${pageWidthPt} 0 0 ${pageHeightPt} 0 0 cm\n/Im0 Do\nQ\n`;
  startObj(5);
  pushStr(`<< /Length ${contentStream.length} >>\nstream\n${contentStream}endstream\nendobj\n`);

  const xrefStart = len;
  pushStr("xref\n0 6\n0000000000 65535 f \n");
  for (let i = 1; i <= 5; i++) {
    pushStr(String(offsets[i]).padStart(10, "0") + " 00000 n \n");
  }
  pushStr(`trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n${xrefStart}\n%%EOF\n`);

  const out = new Uint8Array(len);
  let pos = 0;
  for (const ch of chunks) {
    out.set(ch, pos);
    pos += ch.length;
  }
  return out;
}

export async function exportReviewPng(params: {
  book: Book;
  token: string;
  doc: IllustratedReviewDocument;
  design: IllustratedReviewDesign;
  paperSize?: PagePaperSize;
  hidePrivateDates?: boolean;
}): Promise<{ blob?: Blob; dataUrl?: string }> {
  if (Platform.OS === "web") {
    const canvas = await renderReviewToCanvas(params);
    const dataUrl = canvas.toDataURL("image/png");
    const blob = await new Promise<Blob>((resolve) =>
      canvas.toBlob((b) => resolve(b!), "image/png"),
    );
    const a = document.createElement("a");
    a.href = dataUrl;
    a.download = `${params.book.title.replace(/[^a-z0-9]/gi, "_")}_Review.png`;
    a.click();
    return { blob, dataUrl };
  }
  throw Error("On mobile devices, use Printable PDF / Share Sheet export.");
}

export async function exportReviewPdf(params: {
  book: Book;
  token: string;
  doc: IllustratedReviewDocument;
  design: IllustratedReviewDesign;
  paperSize?: PagePaperSize;
  hidePrivateDates?: boolean;
  share?: boolean;
}): Promise<{ bytes?: Uint8Array }> {
  const { book, doc, design, paperSize = "A4", hidePrivateDates = false, share = false } = params;
  if (Platform.OS === "web") {
    const canvas = await renderReviewToCanvas(params);
    const jpegUrl = canvas.toDataURL("image/jpeg", 0.94);
    const b64 = jpegUrl.split(",")[1];
    const bin = atob(b64);
    const jpegBytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) jpegBytes[i] = bin.charCodeAt(i);
    const ptW = paperSize === "LETTER" ? 612 : 595;
    const ptH = paperSize === "LETTER" ? 792 : 842;
    const pdfBytes = buildPdfFromJpeg(jpegBytes, ptW, ptH, canvas.width, canvas.height);
    const copy = new Uint8Array(pdfBytes.byteLength);
    copy.set(pdfBytes);
    const blob = new Blob([copy.buffer], { type: "application/pdf" });
    if (share && navigator.share && navigator.canShare) {
      const file = new File([blob], `${book.title.replace(/[^a-z0-9]/gi, "_")}_Review.pdf`, {
        type: "application/pdf",
      });
      if (navigator.canShare({ files: [file] })) {
        await navigator.share({ title: `${book.title} — Book Review`, files: [file] });
        return { bytes: pdfBytes };
      }
    }
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `${book.title.replace(/[^a-z0-9]/gi, "_")}_Review_${paperSize}.pdf`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 4000);
    return { bytes: pdfBytes };
  }

  // Native Android / iOS: generate crisp HTML print PDF via expo-print & share via expo-sharing
  const pal = design.palette;
  const sectionsHtml = doc.sectionOrder
    .filter((id) => doc.sections[id]?.visible && doc.sections[id]?.body?.trim())
    .map(
      (id) => `
      <div style="background:${pal.paper};border:1px solid ${pal.accent}44;border-radius:8px;padding:12px;margin-bottom:10px;break-inside:avoid;">
        <h3 style="margin:0 0 6px 0;color:${pal.ink};font-family:Georgia,serif;">${doc.sections[id].heading}</h3>
        <p style="margin:0;color:${pal.body};font-size:13px;line-height:1.45;">${doc.sections[id].body.replace(/\n/g, "<br/>")}</p>
      </div>`,
    )
    .join("");
  const html = `<!doctype html><html><body style="margin:0;padding:28px;background:${pal.bg};color:${pal.ink};font-family:Georgia,serif;">
    <h1 style="text-align:center;margin:0;">${doc.titleHeading}</h1>
    <p style="text-align:center;color:${pal.accent};font-style:italic;margin:4px 0 18px;">${doc.bookTitle} — ${doc.authorName}</p>
    ${doc.ratingStars != null ? `<p style="text-align:center;color:${pal.accent};font-size:18px;">${"★".repeat(Math.floor(doc.ratingStars))} ${doc.ratingStars.toFixed(1)}</p>` : ""}
    ${!hidePrivateDates && doc.completedAt ? `<p style="text-align:center;font-size:12px;color:${pal.meta};">Completed: ${doc.completedAt}</p>` : ""}
    ${doc.featuredQuote ? `<blockquote style="background:${pal.quoteBg};border-left:4px solid ${pal.secondary};padding:12px;margin:12px 0;">“${doc.featuredQuote.text}”<br/><small>— ${doc.featuredQuote.sourceLocation}</small></blockquote>` : ""}
    <div style="column-count:2;column-gap:16px;">${sectionsHtml}</div>
  </body></html>`;
  const { uri } = await Print.printToFileAsync({ html });
  if (share && (await Sharing.isAvailableAsync())) {
    await Sharing.shareAsync(uri, { mimeType: "application/pdf" });
  } else {
    await Print.printAsync({ html });
  }
  return {};
}

export async function shareReviewTextOrNative(book: Book, doc: IllustratedReviewDocument) {
  const summary = `${doc.titleHeading}: ${doc.bookTitle} by ${doc.authorName}${
    doc.ratingStars != null ? ` (${doc.ratingStars} ★)` : ""
  }${doc.featuredQuote ? `\n\n“${doc.featuredQuote.text}”` : ""}`;
  if (Platform.OS === "web") {
    if (navigator.share) await navigator.share({ title: doc.bookTitle, text: summary });
    else await navigator.clipboard.writeText(summary);
  } else {
    await Share.share({ message: summary });
  }
}
