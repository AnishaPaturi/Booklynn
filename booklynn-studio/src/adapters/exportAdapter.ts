export function downloadBlob(blob: Blob, fileName: string) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = fileName;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1500);
}

export function exportTextFile(content: string, fileName: string, mime = "text/plain;charset=utf-8") {
  downloadBlob(new Blob([content], { type: mime }), fileName);
}

export function exportJsonFile(data: unknown, fileName: string) {
  downloadBlob(new Blob([JSON.stringify(data, null, 2)], { type: "application/json" }), fileName);
}

export function exportCsvRows(headers: string[], rows: Array<Array<string | number | boolean | undefined>>, fileName: string) {
  const esc = (v: unknown) => {
    const s = String(v ?? "");
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const csv = [headers.map(esc).join(","), ...rows.map((r) => r.map(esc).join(","))].join("\n");
  exportTextFile(csv, fileName, "text/csv;charset=utf-8");
}

export function exportElementPngViaCanvas(
  renderFn: (ctx: CanvasRenderingContext2D, w: number, h: number) => void,
  width: number,
  height: number,
  fileName: string
) {
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  renderFn(ctx, width, height);
  canvas.toBlob((blob) => {
    if (blob) downloadBlob(blob, fileName);
  }, "image/png");
}

export function openPrintablePdfView(title: string, htmlBody: string) {
  const win = window.open("", "_blank", "width=900,height=720");
  if (!win) return false;
  win.document.write(`<!doctype html><html><head><title>${title}</title>
    <style>
      body { font-family: Georgia, serif; background: #FBF8F3; color: #241812; padding: 40px; max-width: 780px; margin: 0 auto; line-height: 1.6; }
      h1, h2 { color: #6B2D25; }
      blockquote { border-left: 3px solid #C29B47; padding-left: 16px; font-style: italic; color: #3A2A22; }
      @media print { body { background: #fff; padding: 16px; } }
    </style>
  </head><body>${htmlBody}</body></html>`);
  win.document.close();
  win.focus();
  setTimeout(() => win.print(), 250);
  return true;
}

export async function copyToClipboard(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}
