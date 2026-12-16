import * as THREE from "three";
import type { PersonalBook } from "../models/types";

function makeSpineTexture(book: PersonalBook): THREE.CanvasTexture {
  const canvas = document.createElement("canvas");
  canvas.width = 128;
  canvas.height = 512;
  const ctx = canvas.getContext("2d")!;

  ctx.fillStyle = book.spineColor || "#6B2D25";
  ctx.fillRect(0, 0, 128, 512);

  // Linen / leather grain & edge shading
  const grad = ctx.createLinearGradient(0, 0, 128, 0);
  grad.addColorStop(0, "rgba(0,0,0,0.28)");
  grad.addColorStop(0.18, "rgba(255,255,255,0.09)");
  grad.addColorStop(0.82, "rgba(255,255,255,0.03)");
  grad.addColorStop(1, "rgba(0,0,0,0.3)");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, 128, 512);

  // Brass foil raised bands
  ctx.fillStyle = "#C29B47";
  ctx.fillRect(8, 34, 112, 4);
  ctx.fillRect(8, 44, 112, 2);
  ctx.fillRect(8, 468, 112, 2);
  ctx.fillRect(8, 476, 112, 4);

  // Title along spine
  ctx.save();
  ctx.translate(66, 252);
  ctx.rotate(-Math.PI / 2);
  ctx.fillStyle = book.spineLightness > 58 ? "#241812" : "#FBF8F3";
  ctx.font = "600 22px Georgia, serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText(book.title.slice(0, 24), 0, 0);
  ctx.restore();

  // Author surname at base
  ctx.fillStyle = "#C29B47";
  ctx.font = "600 13px sans-serif";
  ctx.textAlign = "center";
  const last = book.author.split(" ").slice(-1)[0] || "";
  ctx.fillText(last.slice(0, 12).toUpperCase(), 64, 452);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function makeFrontCoverTexture(book: PersonalBook): THREE.CanvasTexture {
  const canvas = document.createElement("canvas");
  canvas.width = 256;
  canvas.height = 384;
  const ctx = canvas.getContext("2d")!;

  const bg = book.coverColor || book.spineColor || "#384F3E";
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 256, 384);

  const grad = ctx.createLinearGradient(0, 0, 256, 384);
  grad.addColorStop(0, "rgba(255,245,220,0.12)");
  grad.addColorStop(0.5, "rgba(0,0,0,0)");
  grad.addColorStop(1, "rgba(0,0,0,0.28)");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, 256, 384);

  // Ornamental gold frame
  ctx.strokeStyle = "#C29B47";
  ctx.lineWidth = 3;
  ctx.strokeRect(18, 18, 220, 348);
  ctx.lineWidth = 1;
  ctx.strokeRect(25, 25, 206, 334);

  // Title wrapped
  ctx.fillStyle = "#FBF8F3";
  ctx.font = "600 26px Georgia, serif";
  ctx.textAlign = "center";
  const words = book.title.split(" ");
  let line = "";
  let y = 128;
  for (const w of words) {
    const test = line ? `${line} ${w}` : w;
    if (test.length > 14) {
      ctx.fillText(line, 128, y);
      line = w;
      y += 32;
    } else {
      line = test;
    }
  }
  if (line) ctx.fillText(line, 128, y);

  ctx.fillStyle = "#E6D4B3";
  ctx.font = "italic 16px Georgia, serif";
  ctx.fillText(book.author.slice(0, 24), 128, 304);

  if (book.readingStatus === "COMPLETED") {
    ctx.beginPath();
    ctx.arc(204, 326, 16, 0, Math.PI * 2);
    ctx.fillStyle = "#7A2E24";
    ctx.fill();
    ctx.strokeStyle = "#C29B47";
    ctx.lineWidth = 2;
    ctx.stroke();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function makePageBlockTexture(): THREE.CanvasTexture {
  const canvas = document.createElement("canvas");
  canvas.width = 128;
  canvas.height = 256;
  const ctx = canvas.getContext("2d")!;
  ctx.fillStyle = "#EFE7D6";
  ctx.fillRect(0, 0, 128, 256);
  for (let x = 0; x < 128; x += 3) {
    ctx.fillStyle = x % 6 === 0 ? "rgba(122,78,46,0.14)" : "rgba(255,255,255,0.22)";
    ctx.fillRect(x, 0, 1, 256);
  }
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

let sharedPageTex: THREE.CanvasTexture | null = null;

export interface Book3DBuildOptions {
  frostAmount?: number; // 0..1 for DNF freeze cinematic
  spineTextureOverride?: THREE.Texture;
}

/**
 * Genuine 3D physical book geometry:
 * - Separate front cover board, back cover board, rounded/beveled spine, and recessed page block
 * - Proportional dimensions derived from heightMm and thicknessMm
 * - Hardcover overhang vs flush paperback edges
 */
export function buildGenuineBookMesh(book: PersonalBook, opts: Book3DBuildOptions = {}): THREE.Group {
  const group = new THREE.Group();
  group.name = `book-${book.id}`;
  group.userData.bookId = book.id;

  const h = Math.max(0.42, Math.min(0.76, (book.heightMm || 220) / 360));
  const w = Math.max(0.08, Math.min(0.24, (book.thicknessMm || 32) / 210));
  const d = h * 0.68;

  const isHard = book.bindingType !== "paperback";
  const boardThick = isHard ? 0.011 : 0.005;
  const overhang = isHard ? 0.014 : 0.002;

  if (!sharedPageTex) sharedPageTex = makePageBlockTexture();
  const spineTex = opts.spineTextureOverride || makeSpineTexture(book);
  const frontTex = makeFrontCoverTexture(book);

  const coverMat = new THREE.MeshStandardMaterial({
    color: new THREE.Color(book.coverColor || book.spineColor || "#6B2D25"),
    roughness: isHard ? 0.78 : 0.58,
    metalness: 0.04,
  });
  const frontMat = new THREE.MeshStandardMaterial({
    map: frontTex,
    roughness: isHard ? 0.72 : 0.52,
    metalness: 0.05,
  });
  const spineMat = new THREE.MeshStandardMaterial({
    map: spineTex,
    roughness: 0.72,
    metalness: 0.06,
  });
  const pageMat = new THREE.MeshStandardMaterial({
    map: sharedPageTex,
    roughness: 0.92,
    metalness: 0.0,
  });

  // Page block (recessed slightly inside cover boards)
  const pageGeo = new THREE.BoxGeometry(Math.max(0.04, w - boardThick * 2), h - overhang * 2, d - overhang);
  const pageMesh = new THREE.Mesh(pageGeo, pageMat);
  pageMesh.position.set(0, 0, -overhang * 0.4);
  pageMesh.castShadow = true;
  pageMesh.receiveShadow = true;
  group.add(pageMesh);

  // Front cover (on +X face if standing spine-out toward +Z)
  // Convention: spine faces +Z (front of shelf), front cover faces -X, back cover faces +X
  const frontBoardGeo = new THREE.BoxGeometry(boardThick, h, d);
  const frontBoard = new THREE.Mesh(frontBoardGeo, [frontMat, coverMat, coverMat, coverMat, coverMat, coverMat]);
  frontBoard.position.set(-w / 2 + boardThick / 2, 0, 0);
  frontBoard.castShadow = true;
  frontBoard.receiveShadow = true;
  group.add(frontBoard);

  // Back cover
  const backBoard = new THREE.Mesh(frontBoardGeo, coverMat);
  backBoard.position.set(w / 2 - boardThick / 2, 0, 0);
  backBoard.castShadow = true;
  backBoard.receiveShadow = true;
  group.add(backBoard);

  // Spine plate (+Z side) with subtle bevel
  const spineGeo = new THREE.BoxGeometry(w, h, boardThick * 1.4);
  const spineMesh = new THREE.Mesh(spineGeo, [coverMat, coverMat, coverMat, coverMat, spineMat, coverMat]);
  spineMesh.position.set(0, 0, d / 2 - boardThick * 0.4);
  spineMesh.castShadow = true;
  group.add(spineMesh);

  // Optional frost/ice crystal layer for Screen 24 DNF Ice-Freezing cinematic
  if (opts.frostAmount && opts.frostAmount > 0.01) {
    const f = Math.min(1, opts.frostAmount);
    const frostShell = new THREE.Mesh(
      new THREE.BoxGeometry(w + 0.018 * f, h + 0.018 * f, d + 0.018 * f),
      new THREE.MeshPhysicalMaterial({
        color: new THREE.Color("#CBE7F8"),
        transparent: true,
        opacity: 0.28 + f * 0.44,
        roughness: 0.16,
        metalness: 0.08,
        transmission: 0.35,
      })
    );
    group.add(frostShell);

    const crystalMat = new THREE.MeshStandardMaterial({
      color: "#DCF2FF",
      emissive: "#4D8FB8",
      emissiveIntensity: 0.35 * f,
      roughness: 0.2,
      transparent: true,
      opacity: 0.78 * f,
    });
    const crystalCount = Math.floor(4 + f * 12);
    for (let i = 0; i < crystalCount; i++) {
      const cone = new THREE.Mesh(new THREE.OctahedronGeometry(0.032 * f, 0), crystalMat);
      const angle = (i / crystalCount) * Math.PI * 2;
      cone.position.set(
        Math.cos(angle) * (w * 0.55),
        ((i % 5) - 2) * (h * 0.18),
        Math.sin(angle) * (d * 0.48)
      );
      cone.scale.set(0.7, 1.8, 0.7);
      cone.rotation.set(angle, i * 0.5, 0.4);
      group.add(cone);
    }
  }

  group.userData.dimensions = { w, h, d };
  return group;
}
