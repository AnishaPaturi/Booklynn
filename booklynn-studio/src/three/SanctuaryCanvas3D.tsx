import React, { useEffect, useRef, useState } from "react";
import * as THREE from "three";
import { bookWidthUnits } from "../core/bookshelfEngine";
import type {
  BookshelfRecord,
  GraphicsQuality,
  PersonalBook,
  SanctuaryConfig,
  ShelfMaterialId,
} from "../models/types";
import { buildGenuineBookMesh } from "./BookMeshBuilder";
import {
  buildArticulatedFigurine,
  buildCompanionPet,
  buildDecorationMesh,
  buildReadingPlant,
} from "./FigurineAndDecorBuilder";

export type SceneMode =
  | "splash_closed"
  | "landing"
  | "sanctuary_home"
  | "individual_shelf"
  | "book_inspect"
  | "dnf_freeze"
  | "immersive_open_book"
  | "goal_shelf"
  | "trophy_cabinet";

export interface SanctuaryCanvasProps {
  mode: SceneMode;
  shelf?: BookshelfRecord;
  books: PersonalBook[];
  selectedBook?: PersonalBook;
  sanctuary?: SanctuaryConfig;
  graphicsQuality?: GraphicsQuality;
  reducedMotion?: boolean;
  simplified2D?: boolean;
  dark?: boolean;
  height?: number;
  pageCurlProgress?: number; // 0..1 for immersive open book
  frostAmount?: number; // 0..1 for DNF freeze cinematic
  onSelectBook?: (bookId: string) => void;
  onCaptureRef?: (captureFn: () => string | undefined) => void;
}

const WOOD_HEX: Record<ShelfMaterialId, string> = {
  Walnut: "#5B3821",
  Mahogany: "#662C22",
  "Honey Oak": "#A87744",
  Espresso: "#2E1E16",
  "Aged Ivory": "#DFD4BF",
  Cherry: "#7E3A28",
};

const WALL_HEX: Record<string, string> = {
  Parchment: "#EAE0CE",
  "Cream Linen": "#F3ECE0",
  "Muted Forest": "#34473A",
  "Muted Oxblood": "#562520",
  "Natural Stone": "#CFC6B8",
};

export const SanctuaryCanvas3D: React.FC<SanctuaryCanvasProps> = ({
  mode,
  shelf,
  books,
  selectedBook,
  sanctuary,
  graphicsQuality = "Balanced",
  reducedMotion = false,
  simplified2D = false,
  dark = false,
  height = 380,
  pageCurlProgress = 0,
  frostAmount = 0.85,
  onSelectBook,
  onCaptureRef,
}) => {
  const mountRef = useRef<HTMLDivElement>(null);
  const [webglError, setWebglError] = useState(false);
  const yawRef = useRef(0.18);
  const zoomRef = useRef(1.0);
  const draggingRef = useRef(false);
  const lastXRef = useRef(0);
  const movedRef = useRef(false);

  // Accessible 2D fallback when simplified2D or WebGL unavailable
  if (simplified2D || webglError) {
    const visible = books.slice(0, 12);
    return (
      <div
        className="clay-recessed"
        style={{
          height,
          padding: 18,
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          overflow: "hidden",
        }}
        role="region"
        aria-label={`Accessible 2D representation of ${shelf?.name || mode}`}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <span className="font-serif" style={{ fontWeight: 600, fontSize: 16 }}>
            {shelf?.name || sanctuary?.nameplate || "Booklynn Sanctuary (2D Accessible View)"}
          </span>
          <span className="font-mono-meta" style={{ fontSize: 12, opacity: 0.75 }}>
            {visible.length} volumes
          </span>
        </div>
        <div
          style={{
            display: "flex",
            alignItems: "flex-end",
            gap: 8,
            padding: "16px 12px 10px",
            borderBottom: `10px solid ${WOOD_HEX[shelf?.material || "Walnut"]}`,
            overflowX: "auto",
          }}
        >
          {visible.map((b) => (
            <button
              key={b.id}
              type="button"
              onClick={() => onSelectBook?.(b.id)}
              style={{
                width: Math.max(28, Math.round(b.thicknessMm * 0.72)),
                height: Math.max(120, Math.round(b.heightMm * 0.72)),
                background: b.spineColor,
                color: b.spineLightness > 55 ? "#241812" : "#FBF8F3",
                border: "1px solid rgba(194,155,71,0.55)",
                borderRadius: 5,
                cursor: "pointer",
                writingMode: "vertical-rl",
                textOrientation: "mixed",
                fontSize: 11,
                fontFamily: "var(--font-serif)",
                padding: 4,
              }}
              title={`${b.title} by ${b.author}`}
            >
              {b.title.slice(0, 18)}
            </button>
          ))}
        </div>
      </div>
    );
  }

  useEffect(() => {
    const container = mountRef.current;
    if (!container) return;

    let renderer: THREE.WebGLRenderer;
    try {
      renderer = new THREE.WebGLRenderer({
        antialias: graphicsQuality !== "Low",
        preserveDrawingBuffer: true, // supports widget snapshot capture
        alpha: true,
      });
    } catch {
      setWebglError(true);
      return;
    }

    const dpr =
      graphicsQuality === "Low"
        ? 1
        : graphicsQuality === "Ultra"
          ? Math.min(2, window.devicePixelRatio || 1)
          : Math.min(1.5, window.devicePixelRatio || 1);

    renderer.setPixelRatio(dpr);
    renderer.setSize(container.clientWidth || 640, height);
    renderer.shadowMap.enabled = graphicsQuality !== "Low";
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    container.innerHTML = "";
    container.appendChild(renderer.domElement);

    if (onCaptureRef) {
      onCaptureRef(() => renderer.domElement.toDataURL("image/png"));
    }

    const scene = new THREE.Scene();
    const bgHex =
      mode === "dnf_freeze"
        ? "#101E2B"
        : dark
          ? "#18120F"
          : sanctuary?.environment === "Midnight Study"
            ? "#1B1618"
            : "#EFE7D8";
    scene.background = new THREE.Color(bgHex);
    scene.fog = new THREE.FogExp2(bgHex, 0.045);

    const camera = new THREE.PerspectiveCamera(40, (container.clientWidth || 640) / height, 0.1, 40);
    const baseDist =
      mode === "book_inspect" || mode === "dnf_freeze" || mode === "splash_closed"
        ? 1.8
        : mode === "immersive_open_book"
          ? 2.2
          : 4.8;

    // Warm Academia Lighting
    const ambient = new THREE.AmbientLight(
      mode === "dnf_freeze" ? "#A8D5F2" : dark ? "#FFE2BE" : "#FFF3E0",
      sanctuary?.lightMode === "Off" ? 0.35 : 0.85
    );
    scene.add(ambient);

    const keyLight = new THREE.DirectionalLight(
      mode === "dnf_freeze"
        ? "#BEE6FF"
        : sanctuary?.lightMode === "Cool"
          ? "#E9F1FA"
          : sanctuary?.lightMode === "Neutral"
            ? "#FFF9F0"
            : "#FFD8A8",
      ((sanctuary?.lightBrightness ?? 78) / 100) * 1.65
    );
    keyLight.position.set(2.8, 4.2, 4.5);
    keyLight.castShadow = graphicsQuality !== "Low";
    scene.add(keyLight);

    const warmFill = new THREE.PointLight("#FFBA69", dark ? 1.3 : 0.8, 10);
    warmFill.position.set(-2.2, 1.8, 2.2);
    scene.add(warmFill);

    const rootGroup = new THREE.Group();
    scene.add(rootGroup);

    const interactiveMeshes: THREE.Object3D[] = [];
    const animatables: Array<(t: number) => void> = [];

    if (mode === "splash_closed" || mode === "book_inspect" || mode === "dnf_freeze") {
      const targetBook = selectedBook || books[0];
      if (targetBook) {
        const mesh = buildGenuineBookMesh(targetBook, {
          frostAmount: mode === "dnf_freeze" ? frostAmount : 0,
        });
        mesh.scale.setScalar(1.35);
        rootGroup.add(mesh);
        interactiveMeshes.push(mesh);
        animatables.push((t) => {
          if (!reducedMotion) {
            mesh.rotation.y = Math.sin(t * 0.65) * 0.55 + yawRef.current;
            mesh.position.y = Math.sin(t * 1.1) * 0.035;
          } else {
            mesh.rotation.y = yawRef.current;
          }
        });
      }
    } else if (mode === "immersive_open_book") {
      // Desk + Lamp + Open physical curved-page book
      const desk = new THREE.Mesh(
        new THREE.BoxGeometry(5.2, 0.12, 2.8),
        new THREE.MeshStandardMaterial({ color: "#5C3A22", roughness: 0.78 })
      );
      desk.position.y = -0.32;
      desk.receiveShadow = true;
      rootGroup.add(desk);

      // Left & Right Book Covers
      const coverColor = selectedBook?.coverColor || "#6B2D25";
      const coverMat = new THREE.MeshStandardMaterial({ color: coverColor, roughness: 0.72 });
      const leftCover = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.025, 1.25), coverMat);
      leftCover.position.set(-0.5, -0.24, 0);
      leftCover.rotation.z = -0.05;
      rootGroup.add(leftCover);

      const rightCover = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.025, 1.25), coverMat);
      rightCover.position.set(0.5, -0.24, 0);
      rightCover.rotation.z = 0.05;
      rootGroup.add(rightCover);

      // Curved open page blocks
      const pageMat = new THREE.MeshStandardMaterial({ color: "#F7EFE0", roughness: 0.9 });
      const leftPage = new THREE.Mesh(new THREE.BoxGeometry(0.88, 0.09, 1.18), pageMat);
      leftPage.position.set(-0.46, -0.18, 0);
      leftPage.rotation.z = -0.06;
      rootGroup.add(leftPage);

      const rightPage = new THREE.Mesh(new THREE.BoxGeometry(0.88, 0.09, 1.18), pageMat);
      rightPage.position.set(0.46, -0.18, 0);
      rightPage.rotation.z = 0.06;
      rootGroup.add(rightPage);

      // Turning curved page leaf driven by pageCurlProgress
      const turningLeaf = new THREE.Mesh(
        new THREE.PlaneGeometry(0.86, 1.16, 12, 4),
        new THREE.MeshStandardMaterial({ color: "#FBF8F3", side: THREE.DoubleSide, roughness: 0.85 })
      );
      turningLeaf.rotation.x = -Math.PI / 2;
      turningLeaf.position.set(0.43, -0.125, 0);
      rootGroup.add(turningLeaf);

      animatables.push((t) => {
        const curl = pageCurlProgress > 0 ? pageCurlProgress : reducedMotion ? 0 : (Math.sin(t * 0.9) + 1) * 0.12;
        turningLeaf.rotation.y = -curl * Math.PI * 0.92;
        turningLeaf.position.x = Math.cos(curl * Math.PI) * 0.43;
        turningLeaf.position.y = -0.125 + Math.sin(curl * Math.PI) * 0.28;
      });
    } else if (mode === "trophy_cabinet") {
      const cabinet = new THREE.Mesh(
        new THREE.BoxGeometry(3.8, 2.2, 0.65),
        new THREE.MeshStandardMaterial({ color: "#4A2E1B", roughness: 0.72 })
      );
      cabinet.position.z = -0.25;
      rootGroup.add(cabinet);
      const brassMat = new THREE.MeshStandardMaterial({ color: "#C29B47", metalness: 0.82, roughness: 0.28 });
      const oxbloodMat = new THREE.MeshStandardMaterial({ color: "#7A2E24", roughness: 0.65 });
      for (let i = 0; i < 6; i++) {
        const x = (i % 3) * 1.05 - 1.05;
        const y = i < 3 ? 0.45 : -0.45;
        const medal = new THREE.Mesh(
          i % 2 === 0 ? new THREE.CylinderGeometry(0.22, 0.22, 0.05, 24) : new THREE.TorusKnotGeometry(0.14, 0.04, 48, 8),
          i % 3 === 0 ? oxbloodMat : brassMat
        );
        if (i % 2 === 0) medal.rotation.x = Math.PI / 2;
        medal.position.set(x, y, 0.16);
        rootGroup.add(medal);
        animatables.push((t) => {
          if (!reducedMotion) medal.rotation.y = Math.sin(t * 0.8 + i) * 0.35;
        });
      }
    } else {
      // Full Bookshelf / Sanctuary / Goal Shelf / Landing / Individual Shelf
      const activeShelf = shelf;
      const levels = mode === "goal_shelf" ? 1 : activeShelf?.levels ?? 3;
      const shelfW = activeShelf?.widthUnits ?? 4.8;
      const shelfH = mode === "goal_shelf" ? 1.15 : activeShelf?.heightUnits ?? 3.8;
      const shelfD = activeShelf?.depthUnits ?? 0.72;
      const boardThick = activeShelf?.boardThickness ?? 0.085;
      const woodMat = new THREE.MeshStandardMaterial({
        color: WOOD_HEX[activeShelf?.material || sanctuary?.shelfWood || "Walnut"],
        roughness: 0.76,
        metalness: 0.04,
      });

      // Sanctuary Back Wall
      const wall = new THREE.Mesh(
        new THREE.PlaneGeometry(12, 7.5),
        new THREE.MeshStandardMaterial({
          color: dark ? "#241B16" : WALL_HEX[sanctuary?.wall || "Parchment"] || "#EAE0CE",
          roughness: 0.94,
        })
      );
      wall.position.set(0, 0.2, -shelfD / 2 - 0.12);
      wall.receiveShadow = true;
      rootGroup.add(wall);

      // Back panel
      if (activeShelf?.hasBackPanel !== false) {
        const backPanel = new THREE.Mesh(new THREE.BoxGeometry(shelfW, shelfH, 0.04), woodMat);
        backPanel.position.set(0, 0, -shelfD / 2 + 0.02);
        backPanel.receiveShadow = true;
        rootGroup.add(backPanel);
      }

      // Side uprights (unless Floating)
      if (activeShelf?.style !== "Floating") {
        for (const side of [-1, 1]) {
          const post = new THREE.Mesh(new THREE.BoxGeometry(boardThick, shelfH, shelfD), woodMat);
          post.position.set(side * (shelfW / 2 - boardThick / 2), 0, 0);
          post.castShadow = true;
          post.receiveShadow = true;
          rootGroup.add(post);
        }
      }

      // Horizontal boards per level
      const levelY = (lvl: number) => -shelfH / 2 + 0.15 + lvl * ((shelfH - 0.35) / Math.max(1, levels));
      for (let lvl = 0; lvl <= levels; lvl++) {
        const board = new THREE.Mesh(new THREE.BoxGeometry(shelfW, boardThick, shelfD), woodMat);
        board.position.set(0, levelY(lvl), 0);
        board.castShadow = true;
        board.receiveShadow = true;
        rootGroup.add(board);
      }

      // Brass / Wood nameplate on top frieze
      const plate = new THREE.Mesh(
        new THREE.BoxGeometry(1.15, 0.12, 0.03),
        new THREE.MeshStandardMaterial({
          color: activeShelf?.nameplateStyle === "engraved_wood" ? "#6E472B" : "#C29B47",
          metalness: activeShelf?.nameplateStyle === "engraved_wood" ? 0.1 : 0.72,
          roughness: 0.38,
        })
      );
      plate.position.set(0, shelfH / 2 - 0.11, shelfD / 2 + 0.015);
      rootGroup.add(plate);

      // Glass Cabinet animated doors when applicable
      if (activeShelf?.style === "Glass Cabinet") {
        const glassMat = new THREE.MeshPhysicalMaterial({
          color: "#E8F1EE",
          transparent: true,
          opacity: 0.22,
          roughness: 0.1,
        });
        for (const side of [-1, 1]) {
          const door = new THREE.Mesh(new THREE.BoxGeometry(shelfW * 0.48, shelfH - 0.16, 0.02), glassMat);
          door.position.set(side * (shelfW * 0.24), 0, shelfD / 2 + (activeShelf.glassDoorsOpen ? 0.38 : 0.02));
          door.rotation.y = activeShelf.glassDoorsOpen ? side * 0.85 : 0;
          rootGroup.add(door);
        }
      }

      // Place Books using genuine 3D book geometry
      const bookMap = new Map(books.map((b) => [b.id, b]));
      const placements =
        mode === "goal_shelf"
          ? books
              .filter((b) => b.readingStatus === "COMPLETED")
              .map((b, i) => ({
                bookId: b.id,
                level: 0,
                slotIndex: i,
                xOffset: -shelfW / 2 + 0.55 + i * 0.32,
                orientation: "upright" as const,
              }))
          : activeShelf?.placements ||
            books.slice(0, 14).map((b, i) => ({
              bookId: b.id,
              level: Math.min(levels - 1, Math.floor(i / 5)),
              slotIndex: i % 5,
              xOffset: -shelfW / 2 + 0.65 + (i % 5) * 0.55,
              orientation: i === 2 ? ("front_facing" as const) : ("upright" as const),
            }));

      let stackHeightAccum = 0;
      let lastStackX = NaN;
      placements.forEach((pl, idx) => {
        const book = bookMap.get(pl.bookId);
        if (!book) return;
        const mesh = buildGenuineBookMesh(book);
        const dims = mesh.userData.dimensions as { w: number; h: number; d: number };
        const clampedLvl = Math.max(0, Math.min(levels - 1, pl.level));
        const baseY = levelY(clampedLvl) + boardThick / 2;

        if (pl.orientation === "front_facing") {
          mesh.rotation.y = -Math.PI / 2;
          mesh.position.set(pl.xOffset, baseY + dims.h / 2, 0.04);
        } else if (pl.orientation === "stacked") {
          if (Math.abs(pl.xOffset - lastStackX) > 0.1) stackHeightAccum = 0;
          lastStackX = pl.xOffset;
          mesh.rotation.z = Math.PI / 2;
          mesh.position.set(pl.xOffset, baseY + dims.w / 2 + stackHeightAccum, 0.02);
          stackHeightAccum += dims.w + 0.004;
        } else if (pl.orientation === "leaning_left" || pl.orientation === "leaning_right") {
          mesh.rotation.z = pl.orientation === "leaning_left" ? 0.22 : -0.22;
          mesh.position.set(pl.xOffset, baseY + dims.h / 2, 0.02);
        } else if (pl.orientation === "pulled_forward") {
          mesh.position.set(pl.xOffset, baseY + dims.h / 2, 0.22);
        } else {
          mesh.position.set(pl.xOffset, baseY + dims.h / 2, 0.02);
        }

        // Smooth staggered entrance transition on sort/update
        if (!reducedMotion && mode === "individual_shelf") {
          const targetZ = mesh.position.z;
          mesh.position.z = targetZ + 0.18;
          const delay = idx * 0.035;
          animatables.push((t) => {
            const p = Math.min(1, Math.max(0, (t - delay) / 0.45));
            mesh.position.z = targetZ + 0.18 * (1 - p);
          });
        }

        rootGroup.add(mesh);
        interactiveMeshes.push(mesh);
      });

      // Decorations (Plants, Candles, Fairy lights, Globes)
      for (const dec of activeShelf?.decorations || []) {
        const dMesh = buildDecorationMesh(dec);
        const clampedLvl = Math.max(0, Math.min(levels - 1, dec.level));
        const baseY = levelY(clampedLvl) + boardThick / 2;
        dMesh.position.set(dec.x, baseY + dec.y, dec.z);
        dMesh.rotation.y = dec.rotationY;
        rootGroup.add(dMesh);
        if (dec.assetKind === "candle" || dec.assetKind === "lantern") {
          animatables.push((t) => {
            if (!reducedMotion) {
              dMesh.traverse((obj) => {
                if (obj.userData.isFlame) obj.scale.y = 0.9 + Math.sin(t * 7.5) * 0.15;
              });
            }
          });
        }
      }

      // Articulated Figurines (including shelf-edge sitting with legs hanging below board!)
      for (const fig of activeShelf?.figurines || []) {
        const fMesh = buildArticulatedFigurine(fig);
        const clampedLvl = Math.max(0, Math.min(levels - 1, fig.level));
        const baseY = levelY(clampedLvl) + boardThick / 2;
        const isEdge = fig.pose.startsWith("Shelf-edge sitting");
        fMesh.position.set(fig.x, baseY, isEdge ? shelfD / 2 - 0.1 : 0.08);
        fMesh.rotation.y = fig.rotationY;
        rootGroup.add(fMesh);
      }

      // Sanctuary Companion & Reading Plant flanking shelf
      if (sanctuary) {
        const plant = buildReadingPlant(sanctuary.plant, sanctuary.plantStage);
        plant.position.set(-shelfW / 2 - 0.45, -shelfH / 2 + 0.15, 0.2);
        rootGroup.add(plant);

        const pet = buildCompanionPet(sanctuary.companion);
        pet.position.set(shelfW / 2 + 0.42, -shelfH / 2 + 0.15, 0.35);
        pet.rotation.y = -0.45;
        rootGroup.add(pet);
        animatables.push((t) => {
          if (!reducedMotion) {
            pet.traverse((o) => {
              if (o.userData.isTail) o.rotation.y = Math.sin(t * 2.4) * 0.25;
            });
          }
        });
      }
    }

    const raycaster = new THREE.Raycaster();
    const pointer = new THREE.Vector2();

    const handlePointerDown = (e: PointerEvent) => {
      draggingRef.current = true;
      movedRef.current = false;
      lastXRef.current = e.clientX;
    };

    const handlePointerMove = (e: PointerEvent) => {
      if (!draggingRef.current) return;
      const dx = e.clientX - lastXRef.current;
      if (Math.abs(dx) > 3) movedRef.current = true;
      yawRef.current = Math.max(-1.1, Math.min(1.1, yawRef.current + dx * 0.006));
      lastXRef.current = e.clientX;
    };

    const handlePointerUp = (e: PointerEvent) => {
      const wasClick = !movedRef.current;
      draggingRef.current = false;
      if (!wasClick || !onSelectBook) return;
      const rect = renderer.domElement.getBoundingClientRect();
      pointer.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      pointer.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
      raycaster.setFromCamera(pointer, camera);
      const hits = raycaster.intersectObjects(interactiveMeshes, true);
      if (hits.length > 0) {
        let cur: THREE.Object3D | null = hits[0].object;
        while (cur && !cur.userData.bookId) cur = cur.parent;
        if (cur?.userData.bookId) onSelectBook(cur.userData.bookId);
      }
    };

    const handleWheel = (e: WheelEvent) => {
      e.preventDefault();
      zoomRef.current = Math.max(0.65, Math.min(1.55, zoomRef.current + e.deltaY * 0.0008));
    };

    const handleDblClick = () => {
      yawRef.current = 0.14;
      zoomRef.current = 1.0;
    };

    const dom = renderer.domElement;
    dom.addEventListener("pointerdown", handlePointerDown);
    window.addEventListener("pointermove", handlePointerMove);
    window.addEventListener("pointerup", handlePointerUp);
    dom.addEventListener("wheel", handleWheel, { passive: false });
    dom.addEventListener("dblclick", handleDblClick);

    const handleResize = () => {
      if (!container) return;
      const w = container.clientWidth || 640;
      camera.aspect = w / height;
      camera.updateProjectionMatrix();
      renderer.setSize(w, height);
    };
    window.addEventListener("resize", handleResize);

    let rafId = 0;
    const startMs = performance.now();
    const renderLoop = (now: number) => {
      rafId = requestAnimationFrame(renderLoop);
      if (document.hidden) return; // Suspend hidden rendering
      const t = (now - startMs) / 1000;
      if (mode !== "book_inspect" && mode !== "dnf_freeze" && mode !== "splash_closed") {
        const dist = baseDist * zoomRef.current;
        camera.position.set(Math.sin(yawRef.current) * dist, 0.35, Math.cos(yawRef.current) * dist);
        camera.lookAt(0, 0, 0);
      } else {
        camera.position.set(0, 0.15, baseDist * zoomRef.current);
        camera.lookAt(0, 0, 0);
      }
      for (const fn of animatables) fn(t);
      renderer.render(scene, camera);
    };
    rafId = requestAnimationFrame(renderLoop);

    return () => {
      cancelAnimationFrame(rafId);
      dom.removeEventListener("pointerdown", handlePointerDown);
      window.removeEventListener("pointermove", handlePointerMove);
      window.removeEventListener("pointerup", handlePointerUp);
      dom.removeEventListener("wheel", handleWheel);
      dom.removeEventListener("dblclick", handleDblClick);
      window.removeEventListener("resize", handleResize);
      renderer.dispose();
    };
  }, [mode, shelf, books, selectedBook, sanctuary, graphicsQuality, reducedMotion, dark, height, pageCurlProgress, frostAmount]);

  return (
    <div style={{ position: "relative", borderRadius: 24, overflow: "hidden", border: "1px solid var(--border-clay)" }}>
      <div
        ref={mountRef}
        style={{ width: "100%", height, cursor: "grab", touchAction: "pan-y" }}
        aria-label={`Interactive 3D view: ${shelf?.name || mode}`}
      />
      <div
        style={{
          position: "absolute",
          bottom: 10,
          left: 14,
          right: 14,
          display: "flex",
          justifyContent: "space-between",
          pointerEvents: "none",
          fontSize: 11,
          color: dark || mode === "dnf_freeze" ? "#E8DED0" : "#3A2A22",
          background: dark || mode === "dnf_freeze" ? "rgba(24,18,15,0.68)" : "rgba(251,248,243,0.78)",
          padding: "4px 10px",
          borderRadius: 999,
          backdropFilter: "blur(6px)",
        }}
      >
        <span>Drag to orbit · Scroll to zoom · Double-click to reset</span>
        <span className="font-mono-meta">WebGL · {graphicsQuality}</span>
      </div>
    </div>
  );
};
