import * as THREE from "three";
import type { CompanionId, DecorationPlacement, FigurineConfig, PlantGrowthStage, ReadingPlantType } from "../models/types";

export function buildArticulatedFigurine(fig: FigurineConfig): THREE.Group {
  const root = new THREE.Group();
  root.name = `figurine-${fig.id}`;
  root.userData.figurineId = fig.id;

  const isBronze = fig.style === "Bronze";
  const isMarble = fig.style === "Marble";
  const isCeramic = fig.style === "Ceramic";
  const isChibi = fig.style === "Chibi";

  const makeMat = (hex: string, rough = 0.72) =>
    new THREE.MeshStandardMaterial({
      color: isBronze ? "#9D7B3B" : isMarble ? "#EAE4DA" : hex,
      roughness: isBronze ? 0.35 : isMarble ? 0.42 : isCeramic ? 0.3 : rough,
      metalness: isBronze ? 0.78 : 0.05,
    });

  const skinMat = makeMat(fig.skinTone || "#DFB99B", 0.65);
  const clothMat = makeMat(fig.clothingColor || "#384F3E", 0.78);
  const cloakMat = makeMat(fig.cloakColor || "#6B2D25", 0.82);
  const hairMat = makeMat(fig.hairColor || "#2A201B", 0.72);
  const brassMat = new THREE.MeshStandardMaterial({ color: "#C29B47", roughness: 0.35, metalness: 0.75 });

  const isEdgeSitBoth = fig.pose === "Shelf-edge sitting (both legs)";
  const isEdgeSitOne = fig.pose === "Shelf-edge sitting (one leg)";
  const isSitting = fig.pose === "Sitting" || isEdgeSitBoth || isEdgeSitOne || fig.pose === "Cross-legged";
  const isKneeling = fig.pose === "Kneeling" || fig.pose === "One knee raised";
  const isReclining = fig.pose === "Reclining";

  const hipY = isSitting ? 0.11 : isKneeling ? 0.14 : isReclining ? 0.08 : 0.24;

  const bodyGroup = new THREE.Group();
  bodyGroup.position.y = hipY;
  if (isReclining) bodyGroup.rotation.x = -0.75;
  root.add(bodyGroup);

  // Torso
  const torso = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.065, 0.16, 12), clothMat);
  torso.position.y = 0.09;
  torso.castShadow = true;
  bodyGroup.add(torso);

  // Cloak / Mantle
  const cloak = new THREE.Mesh(new THREE.ConeGeometry(0.09, 0.17, 12, 1, true), cloakMat);
  cloak.position.set(0, 0.08, -0.02);
  cloak.rotation.x = 0.15;
  cloak.castShadow = true;
  bodyGroup.add(cloak);

  // Head (Chibi scales head up gently)
  const headScale = isChibi ? 1.38 : 1.0;
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.055 * headScale, 16, 14), skinMat);
  head.position.y = 0.215 + (isChibi ? 0.02 : 0);
  head.castShadow = true;
  bodyGroup.add(head);

  // Hair cap
  const hair = new THREE.Mesh(new THREE.SphereGeometry(0.058 * headScale, 14, 12, 0, Math.PI * 2, 0, Math.PI * 0.65), hairMat);
  hair.position.copy(head.position);
  hair.rotation.x = -0.25;
  bodyGroup.add(hair);

  if (fig.hairStyle === "long" || fig.hairStyle === "braided" || fig.hairStyle === "wavy") {
    const backHair = new THREE.Mesh(new THREE.BoxGeometry(0.09 * headScale, 0.13, 0.04), hairMat);
    backHair.position.set(0, head.position.y - 0.04, -0.045);
    bodyGroup.add(backHair);
  }

  // Arms
  const makeArm = (side: -1 | 1, angle: number) => {
    const pivot = new THREE.Group();
    pivot.position.set(side * 0.075, 0.15, 0);
    pivot.rotation.x = angle;
    const arm = new THREE.Mesh(new THREE.CapsuleGeometry(0.018, 0.09, 4, 8), clothMat);
    arm.position.y = -0.055;
    arm.castShadow = true;
    pivot.add(arm);

    const hand = new THREE.Mesh(new THREE.SphereGeometry(0.02, 8, 8), skinMat);
    hand.position.y = -0.115;
    pivot.add(hand);

    if (
      fig.accessory !== "none" &&
      ((side === -1 && fig.accessoryHand === "left") || (side === 1 && fig.accessoryHand === "right"))
    ) {
      if (fig.accessory === "book") {
        const miniBook = new THREE.Mesh(
          new THREE.BoxGeometry(0.06, 0.08, 0.018),
          new THREE.MeshStandardMaterial({ color: "#6B2D25", roughness: 0.7 })
        );
        miniBook.position.set(0, -0.125, 0.03);
        miniBook.rotation.x = 0.55;
        pivot.add(miniBook);
      } else if (fig.accessory === "lantern") {
        const lantern = new THREE.Mesh(
          new THREE.CylinderGeometry(0.022, 0.026, 0.055, 6),
          new THREE.MeshStandardMaterial({ color: "#C29B47", emissive: "#FFB84D", emissiveIntensity: 0.85 })
        );
        lantern.position.set(0, -0.155, 0.03);
        pivot.add(lantern);
      } else if (fig.accessory === "sword") {
        const blade = new THREE.Mesh(
          new THREE.BoxGeometry(0.012, 0.22, 0.008),
          new THREE.MeshStandardMaterial({ color: "#B8C0C8", metalness: 0.85, roughness: 0.25 })
        );
        blade.position.set(0, -0.2, 0.03);
        pivot.add(blade);
      } else {
        const prop = new THREE.Mesh(new THREE.ConeGeometry(0.018, 0.07, 8), brassMat);
        prop.position.set(0, -0.13, 0.025);
        pivot.add(prop);
      }
    }
    return pivot;
  };

  bodyGroup.add(makeArm(-1, fig.pose === "Reading" ? -0.95 : fig.leftArmAngle));
  bodyGroup.add(makeArm(1, fig.pose === "Reading" ? -0.95 : fig.rightArmAngle));

  // Legs (with genuine thigh + lower-leg articulation so shelf-edge sitting hangs legs OVER the front board!)
  const makeLeg = (side: -1 | 1, isHanging: boolean) => {
    const legRoot = new THREE.Group();
    legRoot.position.set(side * 0.032, 0.01, 0);

    if (isHanging) {
      // Thigh extends forward (+Z) over shelf edge, lower leg drops DOWN (-Y) below shelf surface!
      const thigh = new THREE.Mesh(new THREE.CapsuleGeometry(0.022, 0.085, 4, 8), clothMat);
      thigh.rotation.x = Math.PI / 2;
      thigh.position.set(0, -0.01, 0.055);
      thigh.castShadow = true;
      legRoot.add(thigh);

      const shin = new THREE.Mesh(new THREE.CapsuleGeometry(0.02, 0.11, 4, 8), clothMat);
      shin.position.set(0, -0.085, 0.105);
      shin.rotation.x = 0.08;
      shin.castShadow = true;
      legRoot.add(shin);

      const boot = new THREE.Mesh(new THREE.BoxGeometry(0.036, 0.028, 0.055), hairMat);
      boot.position.set(0, -0.155, 0.118);
      legRoot.add(boot);
    } else if (isSitting) {
      const leg = new THREE.Mesh(new THREE.CapsuleGeometry(0.022, 0.14, 4, 8), clothMat);
      leg.rotation.x = Math.PI / 2 - 0.15;
      leg.rotation.z = side * (fig.pose === "Cross-legged" ? 0.45 : 0.08);
      leg.position.set(0, -0.01, 0.075);
      legRoot.add(leg);
    } else {
      const leg = new THREE.Mesh(new THREE.CapsuleGeometry(0.022, 0.16, 4, 8), clothMat);
      leg.position.y = -0.11;
      leg.rotation.x = side === -1 ? fig.leftLegAngle * 0.25 : fig.rightLegAngle * 0.25;
      leg.castShadow = true;
      legRoot.add(leg);

      const boot = new THREE.Mesh(new THREE.BoxGeometry(0.036, 0.03, 0.06), hairMat);
      boot.position.set(0, -0.22, 0.015);
      legRoot.add(boot);
    }
    return legRoot;
  };

  bodyGroup.add(makeLeg(-1, isEdgeSitBoth || isEdgeSitOne));
  bodyGroup.add(makeLeg(1, isEdgeSitBoth));

  // Optional base plinth for standing collectibles
  if (!isEdgeSitBoth && !isEdgeSitOne) {
    const base = new THREE.Mesh(new THREE.CylinderGeometry(0.085, 0.095, 0.02, 16), brassMat);
    base.position.y = 0.01;
    base.receiveShadow = true;
    root.add(base);
  }

  root.scale.setScalar(fig.scale || 1);
  return root;
}

export function buildDecorationMesh(dec: DecorationPlacement): THREE.Group {
  const g = new THREE.Group();
  g.name = `decor-${dec.id}`;

  const potMat = new THREE.MeshStandardMaterial({ color: "#9C5B42", roughness: 0.85 });
  const leafMat = new THREE.MeshStandardMaterial({ color: "#384F3E", roughness: 0.72 });
  const brightLeafMat = new THREE.MeshStandardMaterial({ color: "#6D8C74", roughness: 0.68 });
  const brassMat = new THREE.MeshStandardMaterial({ color: "#C29B47", roughness: 0.35, metalness: 0.78 });

  if (dec.assetKind.startsWith("plant_")) {
    const pot = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.065, 0.12, 14), potMat);
    pot.position.y = 0.06;
    pot.castShadow = true;
    g.add(pot);

    const fronds = dec.assetKind === "plant_bonsai" ? 6 : 9;
    for (let i = 0; i < fronds; i++) {
      const ang = (i / fronds) * Math.PI * 2;
      const leaf = new THREE.Mesh(
        new THREE.ConeGeometry(0.045, 0.16, 6),
        i % 2 === 0 ? leafMat : brightLeafMat
      );
      leaf.position.set(Math.cos(ang) * 0.055, 0.16 + (i % 3) * 0.025, Math.sin(ang) * 0.055);
      leaf.rotation.z = Math.cos(ang) * 0.6;
      leaf.rotation.x = Math.sin(ang) * 0.6;
      if (dec.assetKind === "plant_ivy" && i % 3 === 0) {
        leaf.position.y = 0.05;
        leaf.position.z += 0.08;
        leaf.rotation.x = 1.9;
      }
      g.add(leaf);
    }
  } else if (dec.assetKind === "candle" || dec.assetKind === "lantern") {
    const holder = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.07, 0.03, 14), brassMat);
    holder.position.y = 0.015;
    g.add(holder);
    const wax = new THREE.Mesh(
      new THREE.CylinderGeometry(0.03, 0.032, 0.16, 12),
      new THREE.MeshStandardMaterial({ color: "#F6EBD8", roughness: 0.65 })
    );
    wax.position.y = 0.1;
    wax.castShadow = true;
    g.add(wax);
    const flame = new THREE.Mesh(
      new THREE.ConeGeometry(0.014, 0.04, 8),
      new THREE.MeshStandardMaterial({ color: "#FFD97D", emissive: "#FF9F1C", emissiveIntensity: 1.8 })
    );
    flame.position.y = 0.2;
    flame.userData.isFlame = true;
    g.add(flame);
  } else if (dec.assetKind === "fairy_lights") {
    // Catenary cable with warm glowing bulbs
    const curve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(-1.8, 0.02, 0),
      new THREE.Vector3(-0.9, -0.14, 0.03),
      new THREE.Vector3(0, -0.2, 0.04),
      new THREE.Vector3(0.9, -0.14, 0.03),
      new THREE.Vector3(1.8, 0.02, 0),
    ]);
    const wire = new THREE.Mesh(
      new THREE.TubeGeometry(curve, 24, 0.006, 6, false),
      new THREE.MeshStandardMaterial({ color: "#3B2B1E", roughness: 0.8 })
    );
    g.add(wire);
    const bulbMat = new THREE.MeshStandardMaterial({
      color: "#FFE5A3",
      emissive: "#FFB84D",
      emissiveIntensity: 1.4,
    });
    for (let i = 0; i <= 10; i++) {
      const pt = curve.getPoint(i / 10);
      const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.022, 8, 8), bulbMat);
      bulb.position.copy(pt).add(new THREE.Vector3(0, -0.022, 0));
      g.add(bulb);
    }
  } else if (dec.assetKind === "ornament_globe") {
    const stand = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.08, 0.04, 14), brassMat);
    stand.position.y = 0.02;
    g.add(stand);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(0.11, 0.009, 8, 24), brassMat);
    ring.position.y = 0.15;
    ring.rotation.z = 0.35;
    g.add(ring);
    const sphere = new THREE.Mesh(
      new THREE.SphereGeometry(0.09, 18, 16),
      new THREE.MeshStandardMaterial({ color: "#A8B5A2", roughness: 0.55 })
    );
    sphere.position.y = 0.15;
    g.add(sphere);
  } else {
    const trophy = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.07, 0.16, 10), brassMat);
    trophy.position.y = 0.08;
    g.add(trophy);
  }

  g.scale.setScalar(dec.scale || 1);
  return g;
}

export function buildReadingPlant(plant: ReadingPlantType, stage: PlantGrowthStage): THREE.Group {
  const g = new THREE.Group();
  if (plant === "None") return g;
  const scaleByStage =
    stage === "Blooming" ? 1.45 : stage === "Flourishing" ? 1.18 : stage === "Growing" ? 0.92 : 0.65;
  const pot = new THREE.Mesh(
    new THREE.CylinderGeometry(0.14, 0.1, 0.18, 16),
    new THREE.MeshStandardMaterial({ color: "#8C5A37", roughness: 0.85 })
  );
  pot.position.y = 0.09;
  g.add(pot);
  const leafCount = stage === "Blooming" ? 12 : stage === "Flourishing" ? 9 : stage === "Growing" ? 6 : 3;
  const mat = new THREE.MeshStandardMaterial({ color: "#384F3E", roughness: 0.7 });
  for (let i = 0; i < leafCount; i++) {
    const a = (i / leafCount) * Math.PI * 2;
    const leaf = new THREE.Mesh(new THREE.ConeGeometry(0.055 * scaleByStage, 0.24 * scaleByStage, 6), mat);
    leaf.position.set(Math.cos(a) * 0.07, 0.22 + (i % 3) * 0.04, Math.sin(a) * 0.07);
    leaf.rotation.z = Math.cos(a) * 0.5;
    leaf.rotation.x = Math.sin(a) * 0.5;
    g.add(leaf);
  }
  if (stage === "Blooming") {
    const bloom = new THREE.Mesh(
      new THREE.DodecahedronGeometry(0.055),
      new THREE.MeshStandardMaterial({ color: "#C58F7C", emissive: "#6B2D25", emissiveIntensity: 0.2 })
    );
    bloom.position.set(0, 0.42, 0);
    g.add(bloom);
  }
  return g;
}

export function buildCompanionPet(companion: CompanionId): THREE.Group {
  const g = new THREE.Group();
  if (companion === "No Companion") return g;
  const furColor = companion === "Cat" ? "#3B312B" : companion === "Dog" ? "#A67346" : "#EFE6D8";
  const mat = new THREE.MeshStandardMaterial({ color: furColor, roughness: 0.85 });

  const body = new THREE.Mesh(new THREE.SphereGeometry(0.14, 14, 12), mat);
  body.scale.set(1.25, 0.75, 0.9);
  body.position.y = 0.1;
  g.add(body);

  const head = new THREE.Mesh(new THREE.SphereGeometry(0.09, 14, 12), mat);
  head.position.set(0.14, 0.19, 0);
  g.add(head);

  if (companion === "Rabbit") {
    for (const z of [-0.03, 0.03]) {
      const ear = new THREE.Mesh(new THREE.CapsuleGeometry(0.018, 0.09, 4, 8), mat);
      ear.position.set(0.12, 0.31, z);
      g.add(ear);
    }
  } else {
    for (const z of [-0.045, 0.045]) {
      const ear = new THREE.Mesh(new THREE.ConeGeometry(0.03, 0.055, 6), mat);
      ear.position.set(0.14, 0.27, z);
      g.add(ear);
    }
  }

  const tail = new THREE.Mesh(new THREE.CapsuleGeometry(0.018, 0.13, 4, 8), mat);
  tail.position.set(-0.17, 0.15, 0);
  tail.rotation.z = 0.75;
  tail.userData.isTail = true;
  g.add(tail);

  return g;
}
