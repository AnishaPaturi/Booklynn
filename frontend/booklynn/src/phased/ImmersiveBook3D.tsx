import React, { useEffect, useRef, useState } from "react";
import {
  AppState,
  PanResponder,
  Platform,
  Pressable,
  Text,
  View,
} from "react-native";
import { GLView, ExpoWebGLRenderingContext } from "expo-gl";
import * as T from "three";
import { api } from "../api";
import type { Book } from "../library/model";
import { binding } from "../library/Volume";
import { sculpt, type Figure } from "../library/rig";
import { resolvePaperColors } from "./defaults";
import type { ReaderPreferences } from "./types";

type Props = {
  book: Book;
  token: string;
  prefs: ReaderPreferences;
  phaseCFigure?: Figure;
  progressRatio: number; // 0 .. 1
  reduceMotion: boolean;
  canPrev: boolean;
  canNext: boolean;
  isRtl?: boolean;
  onTurnCommit: (direction: 1 | -1) => void;
  onCenterTap: () => void;
  onFallbackConventional: () => void;
  children?: React.ReactNode; // Crisp Reading Content Layer overlaid cleanly onto page rects
};

function makeFallbackCoverTexture(book: Book, side: "front" | "spine" | "back"): T.Texture {
  const color = binding(book.id || book.title);
  if (Platform.OS === "web" && typeof document !== "undefined") {
    const el = document.createElement("canvas");
    el.width = 384;
    el.height = 576;
    const ctx = el.getContext("2d")!;
    ctx.fillStyle = color;
    ctx.fillRect(0, 0, 384, 576);
    ctx.fillStyle = "rgba(255,245,210,0.06)";
    for (let i = 0; i < 576; i += 4) ctx.fillRect(0, i, 384, 1);
    ctx.strokeStyle = "#C29B47";
    ctx.lineWidth = 4;
    ctx.strokeRect(18, 18, 348, 540);
    ctx.fillStyle = "#FEE3AD";
    ctx.textAlign = "center";
    if (side === "spine") {
      ctx.translate(192, 288);
      ctx.rotate(Math.PI / 2);
      ctx.scale(1, 3.2);
      ctx.font = "bold 34px Georgia";
      ctx.fillText(book.title, 0, 12, 460);
    } else if (side === "front") {
      ctx.font = "22px Georgia";
      ctx.fillText("✦", 192, 118);
      ctx.font = "bold 36px Georgia";
      const words = (book.title || "Booklynn").split(" ");
      let line = "";
      let y = 210;
      for (const w of words) {
        if (ctx.measureText(line + w).width > 290 && line) {
          ctx.fillText(line.trim(), 192, y, 290);
          line = "";
          y += 44;
          if (y > 390) break;
        }
        line += w + " ";
      }
      if (y <= 390) ctx.fillText(line.trim(), 192, y, 290);
      ctx.font = "italic 24px Georgia";
      ctx.fillText(book.author || "", 192, 470, 290);
    } else {
      ctx.font = "22px Georgia";
      ctx.fillText(book.publisher || book.author || "", 192, 240, 280);
      ctx.fillText(book.isbn || "✦", 192, 470, 280);
    }
    const tex = new T.CanvasTexture(el);
    tex.colorSpace = T.SRGBColorSpace;
    return tex;
  }
  const bytes = new Uint8Array(64 * 96 * 4);
  for (let i = 0; i < 64 * 96; i++) {
    const gold = i % 64 === 3 || i % 64 === 60;
    const hex = gold ? "#C29B47" : color;
    bytes[i * 4] = parseInt(hex.slice(1, 3), 16);
    bytes[i * 4 + 1] = parseInt(hex.slice(3, 5), 16);
    bytes[i * 4 + 2] = parseInt(hex.slice(5, 7), 16);
    bytes[i * 4 + 3] = 255;
  }
  const tex = new T.DataTexture(bytes, 64, 96);
  tex.needsUpdate = true;
  return tex;
}

function kelvinToHex(k: number): string {
  if (k <= 2700) return "#FFBA75";
  if (k <= 3400) return "#FFD6A0";
  if (k <= 4500) return "#FFECD2";
  return "#F4F8FF";
}

function buildCurvedPageGeometry(width: number, height: number, segsX: number): T.PlaneGeometry {
  const geom = new T.PlaneGeometry(width, height, segsX, 4);
  // Shift pivot to spine edge (x = 0)
  geom.translate(width / 2, 0, 0);
  return geom;
}

function deformPageCurl(
  geom: T.PlaneGeometry,
  width: number,
  sideSign: 1 | -1,
  curlAngle: number,
  archHeight: number,
) {
  const pos = geom.attributes.position as T.BufferAttribute;
  for (let i = 0; i < pos.count; i++) {
    const u = Math.min(1, Math.max(0, Math.abs(pos.getX(i)) / width));
    // Parabolic gentle paper arch near gutter + smooth bend during active turn
    const restArch = Math.sin(u * Math.PI) * archHeight;
    const theta = curlAngle * (0.25 + 0.75 * u);
    const r = u * width;
    const x = sideSign * r * Math.cos(theta);
    const z = r * Math.sin(Math.abs(theta)) + restArch * (1 - Math.min(1, Math.abs(curlAngle) / 1.5));
    pos.setX(i, x);
    pos.setZ(i, z);
  }
  pos.needsUpdate = true;
  geom.computeVertexNormals();
}

export function ImmersiveBook3D({
  book,
  token,
  prefs,
  phaseCFigure,
  progressRatio,
  reduceMotion,
  canPrev,
  canNext,
  isRtl = false,
  onTurnCommit,
  onCenterTap,
  onFallbackConventional,
  children,
}: Props) {
  const paper = resolvePaperColors(prefs);
  const [glFailed, setGlFailed] = useState(false);
  const [openingDone, setOpeningDone] = useState(
    reduceMotion || prefs.skipOpeningAnimation,
  );
  const [isTurning, setIsTurning] = useState(false);

  const live = useRef({
    prefs,
    phaseCFigure,
    progressRatio,
    canPrev,
    canNext,
    isRtl,
    openingDone,
  });
  live.current = {
    prefs,
    phaseCFigure,
    progressRatio,
    canPrev,
    canNext,
    isRtl,
    openingDone,
  };

  const turnAngleRef = useRef(0); // 0 = settled, >0 turning left->right (prev), <0 turning right->left (next)
  const turnDirRef = useRef<0 | 1 | -1>(0);
  const turningLockRef = useRef(false);
  const animTargetRef = useRef<{ target: number; commitDir: 0 | 1 | -1 } | null>(null);
  const redrawRef = useRef<() => void>(() => {});
  const disposeRef = useRef<() => void>(() => {});
  const skipOpeningRef = useRef<() => void>(() => {});

  function triggerAnimatedTurn(dir: 1 | -1) {
    if (!live.current.openingDone || turningLockRef.current) return;
    if (dir === 1 && !live.current.canNext) return;
    if (dir === -1 && !live.current.canPrev) return;
    turningLockRef.current = true;
    setIsTurning(true);
    turnDirRef.current = dir;
    if (reduceMotion) {
      turnAngleRef.current = 0;
      turnDirRef.current = 0;
      turningLockRef.current = false;
      setIsTurning(false);
      onTurnCommit(dir);
      return;
    }
    turnAngleRef.current = dir === 1 ? 0.05 : -0.05;
    animTargetRef.current = {
      target: dir === 1 ? Math.PI : -Math.PI,
      commitDir: dir,
    };
    redrawRef.current();
  }

  const pan = useRef(
    PanResponder.create({
      onStartShouldSetPanResponder: () => false,
      onMoveShouldSetPanResponder: (_, g) =>
        live.current.openingDone &&
        !turningLockRef.current &&
        Math.abs(g.dx) > 12 &&
        Math.abs(g.dx) > Math.abs(g.dy) * 1.3,
      onPanResponderGrant: () => {
        if (turningLockRef.current) return;
        turnDirRef.current = 0;
        turnAngleRef.current = 0;
      },
      onPanResponderMove: (_, g) => {
        if (!live.current.openingDone || turningLockRef.current) return;
        const effectiveDx = live.current.isRtl ? -g.dx : g.dx;
        if (effectiveDx < -8 && live.current.canNext) {
          turnDirRef.current = 1;
          setIsTurning(true);
          const ratio = Math.min(1, Math.abs(effectiveDx) / 220);
          turnAngleRef.current = ratio * Math.PI;
          redrawRef.current();
        } else if (effectiveDx > 8 && live.current.canPrev) {
          turnDirRef.current = -1;
          setIsTurning(true);
          const ratio = Math.min(1, Math.abs(effectiveDx) / 220);
          turnAngleRef.current = -ratio * Math.PI;
          redrawRef.current();
        } else if (Math.abs(effectiveDx) <= 8) {
          turnDirRef.current = 0;
          turnAngleRef.current = 0;
          setIsTurning(false);
          redrawRef.current();
        }
      },
      onPanResponderRelease: (_, g) => {
        if (!live.current.openingDone || turningLockRef.current) return;
        const dir = turnDirRef.current;
        if (!dir) {
          if (Math.hypot(g.dx, g.dy) < 7) onCenterTap();
          return;
        }
        const progress = Math.abs(turnAngleRef.current) / Math.PI;
        const fastSwipe = Math.abs(g.vx) > 0.45;
        turningLockRef.current = true;
        if (progress >= 0.28 || fastSwipe) {
          animTargetRef.current = {
            target: dir === 1 ? Math.PI : -Math.PI,
            commitDir: dir,
          };
        } else {
          // Cancel partial turn: spring back smoothly
          animTargetRef.current = {
            target: 0,
            commitDir: 0,
          };
        }
        redrawRef.current();
      },
      onPanResponderTerminate: () => {
        turnAngleRef.current = 0;
        turnDirRef.current = 0;
        turningLockRef.current = false;
        setIsTurning(false);
        redrawRef.current();
      },
    }),
  ).current;

  useEffect(() => {
    redrawRef.current();
  }, [prefs, phaseCFigure, progressRatio, openingDone]);

  useEffect(() => () => disposeRef.current(), []);

  function initGl(gl: ExpoWebGLRenderingContext) {
    try {
      const w = gl.drawingBufferWidth;
      const h = gl.drawingBufferHeight;
      const renderer = new T.WebGLRenderer({
        context: gl as unknown as WebGL2RenderingContext,
        canvas:
          gl.canvas ||
          ({
            width: w,
            height: h,
            style: {},
            addEventListener() {},
            removeEventListener() {},
          } as unknown as HTMLCanvasElement),
        antialias: prefs.renderQuality !== "low",
      });

      const scene = new T.Scene();
      const camera = new T.PerspectiveCamera(34, w / Math.max(1, h), 0.1, 30);

      const cube = new T.BoxGeometry();
      const ball = new T.SphereGeometry(0.5, 14, 10);
      const segs = prefs.renderQuality === "low" ? 6 : prefs.renderQuality === "high" ? 18 : 12;
      const pageW = 1.48;
      const pageH = 2.12;
      const leftSheetGeom = buildCurvedPageGeometry(pageW, pageH, segs);
      const rightSheetGeom = buildCurvedPageGeometry(pageW, pageH, segs);
      const turnSheetGeom = buildCurvedPageGeometry(pageW, pageH, segs);

      deformPageCurl(leftSheetGeom, pageW, -1, 0, 0.045);
      deformPageCurl(rightSheetGeom, pageW, 1, 0, 0.045);

      const mats = new Map<string, T.MeshStandardMaterial>();
      const frontTex = makeFallbackCoverTexture(book, "front");
      const spineTex = makeFallbackCoverTexture(book, "spine");
      const backTex = makeFallbackCoverTexture(book, "back");
      const textures: T.Texture[] = [frontTex, spineTex, backTex];

      const coverColor = binding(book.id || book.title);
      const boardMat = new T.MeshStandardMaterial({ color: coverColor, roughness: 0.72 });
      const frontMat = new T.MeshStandardMaterial({ map: frontTex, roughness: 0.65 });
      const spineMat = new T.MeshStandardMaterial({ map: spineTex, roughness: 0.68 });
      const backMat = new T.MeshStandardMaterial({ map: backTex, roughness: 0.68 });
      const paperMat = new T.MeshStandardMaterial({
        color: paper.bg,
        roughness: 0.9,
        side: T.DoubleSide,
      });
      const pageEdgeMat = new T.MeshStandardMaterial({ color: "#DFD1B4", roughness: 0.85 });
      const gutterShadowMat = new T.MeshStandardMaterial({
        color: "#22160F",
        transparent: true,
        opacity: 0.24,
        depthWrite: false,
      });

      const root = new T.Group();
      const envGroup = new T.Group();
      const bookRig = new T.Group();
      const leftCoverPivot = new T.Group();
      const rightCoverPivot = new T.Group();
      const turningPagePivot = new T.Group();
      scene.add(root);
      root.add(envGroup, bookRig);

      // Desk & backdrop
      const deskMat = new T.MeshStandardMaterial({ color: prefs.deskColor, roughness: 0.78 });
      const desk = new T.Mesh(cube, deskMat);
      desk.scale.set(9.5, 0.22, 5.2);
      desk.position.set(0, -0.25, 0);
      root.add(desk);

      // Contact shadow under the book
      const shadowPlate = new T.Mesh(cube, gutterShadowMat);
      shadowPlate.scale.set(3.25, 0.01, 2.3);
      shadowPlate.position.set(0, -0.135, 0.04);
      bookRig.add(shadowPlate);

      // Spine cradle
      const spineMesh = new T.Mesh(cube, [boardMat, spineMat, boardMat, boardMat, boardMat, boardMat]);
      spineMesh.scale.set(0.14, 2.24, 0.05);
      spineMesh.rotation.x = -Math.PI / 2;
      spineMesh.position.set(0, -0.1, 0);
      bookRig.add(spineMesh);

      // Left cover hinged from spine
      leftCoverPivot.position.set(-0.04, -0.1, 0);
      const leftBoard = new T.Mesh(cube, [boardMat, boardMat, boardMat, boardMat, frontMat, backMat]);
      leftBoard.scale.set(1.56, 2.24, 0.04);
      leftBoard.position.set(-0.78, 0, 0);
      leftCoverPivot.rotation.x = -Math.PI / 2;
      bookRig.add(leftCoverPivot);
      leftCoverPivot.add(leftBoard);

      // Right cover hinged from spine
      rightCoverPivot.position.set(0.04, -0.1, 0);
      const rightBoard = new T.Mesh(cube, [boardMat, boardMat, boardMat, boardMat, boardMat, backMat]);
      rightBoard.scale.set(1.56, 2.24, 0.04);
      rightBoard.position.set(0.78, 0, 0);
      rightCoverPivot.rotation.x = -Math.PI / 2;
      bookRig.add(rightCoverPivot);
      rightCoverPivot.add(rightBoard);

      // Left & right page stacks
      const leftStack = new T.Mesh(cube, pageEdgeMat);
      const rightStack = new T.Mesh(cube, pageEdgeMat);
      bookRig.add(leftStack, rightStack);

      // Curved open paper surfaces
      const leftSheet = new T.Mesh(leftSheetGeom, paperMat);
      leftSheet.rotation.x = -Math.PI / 2;
      const rightSheet = new T.Mesh(rightSheetGeom, paperMat);
      rightSheet.rotation.x = -Math.PI / 2;
      bookRig.add(leftSheet, rightSheet);

      // Active turning page
      const turnSheet = new T.Mesh(turnSheetGeom, paperMat);
      turnSheet.rotation.x = -Math.PI / 2;
      turningPagePivot.visible = false;
      turningPagePivot.add(turnSheet);
      bookRig.add(turningPagePivot);

      // Lighting
      const hemi = new T.HemisphereLight("#FFF3DE", "#4F3728", 1.1);
      const keyLight = new T.DirectionalLight("#FFE8C8", 1.45);
      keyLight.position.set(-2.5, 4.5, 3.8);
      const lampLight = new T.PointLight("#FFD29B", 1.8, 9);
      lampLight.position.set(-1.35, 1.4, -0.45);
      scene.add(hemi, keyLight, lampLight);

      let envSig = "";
      let frame = 0;
      let active = true;
      let dead = false;
      const openStart = Date.now();

      skipOpeningRef.current = () => {
        if (!live.current.openingDone) {
          setOpeningDone(true);
          redrawRef.current();
        }
      };

      function rebuildEnvironment() {
        const p = live.current.prefs;
        const fig = live.current.phaseCFigure;
        const nextSig = JSON.stringify([
          p.environmentPreset,
          p.deskColor,
          p.deskMaterial,
          p.lampStyle,
          p.distractionFreeEnv,
          p.deskObjects,
          p.usePhaseCFigurine,
          fig,
        ]);
        if (nextSig === envSig) return;
        envSig = nextSig;
        envGroup.clear();
        mats.forEach((m) => m.dispose());
        mats.clear();
        deskMat.color.set(p.deskColor || "#5C3A21");
        deskMat.roughness = p.deskMaterial === "stone" ? 0.92 : p.deskMaterial === "linen" ? 0.95 : 0.72;

        if (p.distractionFreeEnv) return;

        const addMesh = (
          parent: T.Group,
          color: string,
          x: number,
          y: number,
          z: number,
          sx: number,
          sy: number,
          sz: number,
          round = false,
        ) => {
          if (!mats.has(color)) {
            mats.set(color, new T.MeshStandardMaterial({ color, roughness: 0.65 }));
          }
          const m = new T.Mesh(round ? ball : cube, mats.get(color));
          m.position.set(x, y, z);
          m.scale.set(sx, sy, sz);
          parent.add(m);
          return m;
        };

        for (const obj of p.deskObjects) {
          // Enforce safe placement outside the book reading zone
          const safeX = Math.abs(obj.x) < 1.15 && Math.abs(obj.z) < 0.85
            ? (obj.x >= 0 ? 1.45 : -1.45)
            : obj.x;
          const g = new T.Group();
          g.position.set(safeX, -0.14, obj.z);
          g.scale.setScalar(obj.scale);
          g.rotation.y = (obj.rotation * Math.PI) / 180;
          envGroup.add(g);

          if (obj.kind === "lamp") {
            addMesh(g, "#B88E38", 0, 0.04, 0, 0.28, 0.07, 0.28, true);
            addMesh(g, "#B88E38", 0, 0.42, 0, 0.045, 0.78, 0.045);
            addMesh(g, "#384F3E", 0.08, 0.8, 0.08, 0.34, 0.16, 0.22);
          } else if (obj.kind === "candle") {
            addMesh(g, "#9A7A42", 0, 0.03, 0, 0.18, 0.05, 0.18, true);
            addMesh(g, "#F3ECE1", 0, 0.2, 0, 0.1, 0.3, 0.1, true);
            addMesh(g, "#FFAE42", 0, 0.39, 0, 0.04, 0.09, 0.04, true);
          } else if (obj.kind === "plant") {
            addMesh(g, "#8C5A37", 0, 0.11, 0, 0.22, 0.22, 0.22, true);
            for (let i = 0; i < 5; i++) {
              const a = (i / 5) * Math.PI * 2;
              addMesh(g, "#384F3E", Math.cos(a) * 0.09, 0.28, Math.sin(a) * 0.09, 0.12, 0.2, 0.06, true);
            }
          } else if (obj.kind === "companion") {
            addMesh(g, "#4A3A31", 0, 0.11, 0, 0.28, 0.18, 0.22, true);
            addMesh(g, "#4A3A31", 0.12, 0.2, 0.04, 0.14, 0.14, 0.14, true);
          } else if (obj.kind === "figurine") {
            if (p.usePhaseCFigurine && fig) {
              const sculpted = sculpt(fig, cube, ball, mats);
              sculpted.position.set(0, 0.02, 0);
              sculpted.scale.setScalar(0.55);
              sculpted.rotation.y = 0;
              g.add(sculpted);
            } else {
              addMesh(g, "#C29B47", 0, 0.03, 0, 0.22, 0.05, 0.22, true);
              addMesh(g, "#6B2D25", 0, 0.24, 0, 0.14, 0.36, 0.12, true);
              addMesh(g, "#E2C3A4", 0, 0.46, 0, 0.12, 0.13, 0.12, true);
            }
          } else {
            addMesh(g, "#C29B47", 0, 0.06, 0, 0.2, 0.1, 0.2, true);
            addMesh(g, "#6B2D25", 0, 0.14, 0, 0.12, 0.12, 0.12, true);
          }
        }
      }

      function render() {
        frame = 0;
        if (!active || dead) return;
        const { prefs: p, progressRatio: prog } = live.current;
        const resolvedPaper = resolvePaperColors(p);
        paperMat.color.set(resolvedPaper.bg);
        scene.background = new T.Color(resolvedPaper.isDark ? "#140F0C" : "#EAE2D3");

        rebuildEnvironment();

        // Update lighting
        hemi.intensity = 0.35 + (p.ambientIntensity / 100) * 1.25;
        keyLight.intensity = 0.5 + (p.lightIntensity / 100) * 1.3;
        const lampHex = kelvinToHex(p.lightTemperature);
        lampLight.color.set(lampHex);
        lampLight.intensity = p.lampStyle === "none" ? 0 : (p.lightIntensity / 100) * 2.4;

        // Camera angle & book tilt
        const camRad = (p.cameraAngle * Math.PI) / 180;
        camera.position.set(Math.sin(camRad) * 0.9, 3.65, 2.85 * Math.cos(camRad));
        camera.lookAt(p.bookOffsetX, -0.05, 0.05);
        bookRig.position.x = p.bookOffsetX;
        bookRig.rotation.x = ((p.bookTilt - 8) * Math.PI) / 180;

        // Book-opening animation (0 -> 1 over ~950 ms)
        let openP = live.current.openingDone ? 1 : Math.min(1, (Date.now() - openStart) / 950);
        if (openP >= 1 && !live.current.openingDone) {
          setOpeningDone(true);
        }
        const easedOpen = 1 - Math.pow(1 - openP, 3);

        // Cover hinge & closed-to-open glide
        bookRig.position.z = (1 - easedOpen) * 0.45;
        bookRig.rotation.y = (1 - easedOpen) * 0.55;
        // Front cover starts folded over right cover (rotation.y = PI) and opens flat to left (rotation.y = 0)
        leftCoverPivot.rotation.y = (1 - easedOpen) * -Math.PI;

        // Dynamic page stack thicknesses reflecting reading progress
        const totalThick = Math.max(0.08, Math.min(0.28, (book.totalPages || 280) * 0.00055));
        const leftThick = Math.max(0.015, totalThick * Math.max(0.05, prog));
        const rightThick = Math.max(0.015, totalThick * Math.max(0.05, 1 - prog));

        leftStack.visible = easedOpen > 0.45;
        rightStack.visible = easedOpen > 0.15;
        leftSheet.visible = easedOpen > 0.6;
        rightSheet.visible = easedOpen > 0.35;

        leftStack.scale.set(1.48, leftThick, 2.12);
        leftStack.position.set(-0.77, -0.08 + leftThick / 2, 0);
        rightStack.scale.set(1.48, rightThick, 2.12);
        rightStack.position.set(0.77, -0.08 + rightThick / 2, 0);

        leftSheet.position.set(-0.02, -0.078 + leftThick, 0);
        rightSheet.position.set(0.02, -0.078 + rightThick, 0);

        // Page turn animation step
        if (animTargetRef.current) {
          const { target, commitDir } = animTargetRef.current;
          const diff = target - turnAngleRef.current;
          if (Math.abs(diff) < 0.08) {
            turnAngleRef.current = 0;
            turnDirRef.current = 0;
            animTargetRef.current = null;
            turningLockRef.current = false;
            setIsTurning(false);
            if (commitDir !== 0) {
              onTurnCommit(commitDir);
            }
          } else {
            turnAngleRef.current += diff * 0.28;
          }
        }

        const activeDir = turnDirRef.current;
        if (activeDir !== 0 && easedOpen >= 1) {
          turningPagePivot.visible = true;
          turningPagePivot.position.set(0, -0.072 + Math.max(leftThick, rightThick), 0);
          if (activeDir === 1) {
            // Turning from right page to left page
            deformPageCurl(turnSheetGeom, pageW, 1, turnAngleRef.current, 0.06);
          } else {
            // Turning from left page to right page
            deformPageCurl(turnSheetGeom, pageW, -1, turnAngleRef.current, 0.06);
          }
        } else {
          turningPagePivot.visible = false;
        }

        renderer.render(scene, camera);
        gl.endFrameEXP();

        if (openP < 1 || animTargetRef.current) {
          redrawRef.current();
        }
      }

      redrawRef.current = () => {
        if (!frame && active && !dead) {
          frame = requestAnimationFrame(() => {
            try {
              render();
            } catch {
              setGlFailed(true);
            }
          });
        }
      };

      const sub = AppState.addEventListener("change", (state) => {
        active = state === "active";
        if (active) redrawRef.current();
      });

      // Load actual cover artwork when available
      if (Platform.OS === "web") {
        const uri = book.hasCover
          ? null
          : /^\d+$/.test(book.details.cover || "")
            ? `https://covers.openlibrary.org/b/id/${book.details.cover}-M.jpg`
            : null;
        if (uri) {
          new T.TextureLoader().load(uri, (tex) => {
            if (dead) {
              tex.dispose();
              return;
            }
            tex.colorSpace = T.SRGBColorSpace;
            textures.push(tex);
            frontMat.map = tex;
            frontMat.needsUpdate = true;
            redrawRef.current();
          });
        } else if (book.hasCover) {
          api<Blob>(`/books/${book.id}/cover`, token, undefined, undefined, true)
            .then((blob) => {
              const reader = new FileReader();
              reader.onload = () => {
                if (dead || typeof reader.result !== "string") return;
                new T.TextureLoader().load(reader.result, (tex) => {
                  if (dead) {
                    tex.dispose();
                    return;
                  }
                  tex.colorSpace = T.SRGBColorSpace;
                  textures.push(tex);
                  frontMat.map = tex;
                  frontMat.needsUpdate = true;
                  redrawRef.current();
                });
              };
              reader.readAsDataURL(blob);
            })
            .catch(() => {});
        }
      }

      // Load uploaded spine & back jacket textures if present
      for (const side of ["spine", "back"] as const) {
        if (!book[side]) continue;
        api<ArrayBuffer>(
          `/library/${book.id}/jacket/${side}?rgba=true`,
          token,
          undefined,
          undefined,
          "bytes",
        )
          .then((buf) => {
            if (dead) return;
            const dv = new DataView(buf);
            const tw = dv.getInt32(0);
            const th = dv.getInt32(4);
            if (tw <= 0 || th <= 0 || buf.byteLength !== 8 + tw * th * 4) return;
            const tex = new T.DataTexture(new Uint8Array(buf, 8), tw, th, T.RGBAFormat);
            tex.colorSpace = T.SRGBColorSpace;
            tex.magFilter = T.LinearFilter;
            tex.minFilter = T.LinearFilter;
            tex.needsUpdate = true;
            textures.push(tex);
            const target = side === "spine" ? spineMat : backMat;
            target.map = tex;
            target.needsUpdate = true;
            redrawRef.current();
          })
          .catch(() => {});
      }

      disposeRef.current = () => {
        dead = true;
        sub.remove();
        cancelAnimationFrame(frame);
        cube.dispose();
        ball.dispose();
        leftSheetGeom.dispose();
        rightSheetGeom.dispose();
        turnSheetGeom.dispose();
        textures.forEach((t) => t.dispose());
        mats.forEach((m) => m.dispose());
        [boardMat, frontMat, spineMat, backMat, paperMat, pageEdgeMat, gutterShadowMat, deskMat].forEach((m) =>
          m.dispose(),
        );
        renderer.dispose();
      };

      redrawRef.current();
    } catch {
      setGlFailed(true);
    }
  }

  if (glFailed) {
    return (
      <View
        style={{
          flex: 1,
          backgroundColor: paper.bg,
          justifyContent: "center",
          alignItems: "center",
          padding: 24,
          gap: 12,
        }}
      >
        <Text style={{ fontFamily: "Title", fontSize: 22, color: paper.text }}>
          3D acceleration unavailable on this device
        </Text>
        <Text style={{ fontFamily: "Body", fontSize: 14, color: paper.meta, textAlign: "center" }}>
          Switching to Conventional Reader preserves your exact reading location, highlights, and session.
        </Text>
        <Pressable
          onPress={onFallbackConventional}
          style={{ backgroundColor: paper.accent, paddingHorizontal: 16, paddingVertical: 11, borderRadius: 9 }}
        >
          <Text style={{ color: "#fff" }}>Switch to Conventional Reader</Text>
        </Pressable>
      </View>
    );
  }

  return (
    <View style={{ flex: 1, position: "relative", overflow: "hidden" }} {...pan.panHandlers}>
      {/* Layer 1: 3D Scene Layer */}
      <GLView
        style={{ position: "absolute", inset: 0 }}
        onContextCreate={(gl) => {
          disposeRef.current();
          initGl(gl);
        }}
      />

      {/* Layer 2: Crisp Selectable Reading Content Layer aligned over the open 3D book */}
      {openingDone && (
        <View
          pointerEvents={isTurning ? "none" : "box-none"}
          style={{
            flex: 1,
            justifyContent: "center",
            alignItems: "center",
            paddingHorizontal: 16,
            paddingVertical: 18,
            opacity: isTurning ? 0.15 : 1,
          }}
        >
          <View
            style={{
              width: "100%",
              maxWidth: 920,
              height: "88%",
              backgroundColor: `${paper.bg}F4`,
              borderRadius: 6,
              borderWidth: 1,
              borderColor: `${paper.border}CC`,
              shadowColor: "#18120F",
              shadowOpacity: 0.25,
              shadowRadius: 18,
              elevation: 8,
              overflow: "hidden",
            }}
          >
            {children}
          </View>
        </View>
      )}

      {/* Book-opening Skip button & subtle corner turn buttons */}
      {!openingDone && (
        <View style={{ position: "absolute", bottom: 28, alignSelf: "center" }}>
          <Pressable
            accessibilityRole="button"
            onPress={() => skipOpeningRef.current()}
            style={{
              backgroundColor: "#241812CC",
              paddingHorizontal: 16,
              paddingVertical: 10,
              borderRadius: 20,
              borderWidth: 1,
              borderColor: "#C29B47",
            }}
          >
            <Text style={{ color: "#FBF8F3", fontFamily: "Body", fontSize: 13 }}>
              Skip Opening Animation
            </Text>
          </Pressable>
        </View>
      )}

      {openingDone && (
        <>
          {canPrev && (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Turn to previous page"
              onPress={() => triggerAnimatedTurn(-1)}
              style={{
                position: "absolute",
                left: 8,
                bottom: 14,
                paddingHorizontal: 12,
                paddingVertical: 8,
                backgroundColor: "#241812AA",
                borderRadius: 16,
              }}
            >
              <Text style={{ color: "#FBF8F3", fontFamily: "Mono", fontSize: 12 }}>‹ Turn Back</Text>
            </Pressable>
          )}
          {canNext && (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Turn to next page"
              onPress={() => triggerAnimatedTurn(1)}
              style={{
                position: "absolute",
                right: 8,
                bottom: 14,
                paddingHorizontal: 12,
                paddingVertical: 8,
                backgroundColor: "#241812AA",
                borderRadius: 16,
              }}
            >
              <Text style={{ color: "#FBF8F3", fontFamily: "Mono", fontSize: 12 }}>Turn Page ›</Text>
            </Pressable>
          )}
        </>
      )}
    </View>
  );
}
