import * as T from "three";
export const options = {
  pose: ["standing", "sitting", "edge", "leaning", "reclining"],
  expression: ["smile", "neutral", "frown", "wink"],
  haircut: ["bob", "bun", "short", "bald"],
  outfit: ["coat", "dress", "shirt"],
  accessory: ["none", "hat", "scarf", "glasses"],
  material: ["clay", "brass", "porcelain"],
  texture: ["plain", "stripes", "dots"],
  style: ["classic", "chibi"],
  prop: ["none", "book", "flower"],
  row: ["middle", "bottom"],
};
export const bounds = {
  leftArm: [-135, 135],
  rightArm: [-135, 135],
  leftLeg: [-28, 28],
  rightLeg: [-28, 28],
  size: [60, 110],
  turn: [-90, 90],
  x: [-140, 140],
};
export const colors = {
  skin: "#bf8059",
  hair: "#38211d",
  cloth: "#8b3941",
  eyes: "#241916",
};

export const initial = {
  ...colors,
  ...(Object.fromEntries(
    Object.entries(options).map(([k, v]) => [k, v[0]]),
  ) as Record<keyof typeof options, string>),
  ...(Object.fromEntries(
    Object.keys(bounds).map((k) => [k, k === "size" ? 100 : 0]),
  ) as Record<keyof typeof bounds, number>),
};
export type Figure = typeof initial;
export type ShelfScene = {
  schema: 1;
  name: string;
  visible: boolean;
  figure: Figure;
  wood: string;
  order: string[];
};
export const emptyScene: ShelfScene = {
  schema: 1,
  name: "The Reader",
  visible: false,
  figure: initial,
  wood: "Antique oak",
  order: [],
};
export function ordered<B extends { id: string }>(books: B[], ids: string[]) {
  const index = new Map(ids.map((id, i) => [id, i]));
  return [...books].sort(
    (a, b) => (index.get(a.id) ?? Infinity) - (index.get(b.id) ?? Infinity),
  );
}
export function sculpt(
  f: Figure,
  cube: T.BoxGeometry,
  ball: T.SphereGeometry,
  mats: Map<string, T.MeshStandardMaterial>,
) {
  const group = (parent: T.Group, x: number, y: number, z: number) => {
    const g = new T.Group();
    g.position.set(x, y, z);
    parent.add(g);
    return g;
  };
  const root = new T.Group(),
    rad = Math.PI / 180;
  function piece(
    g: T.Group,
    c: string,
    x: number,
    y: number,
    z: number,
    w: number,
    h: number,
    d: number,
    round = true,
  ) {
    const key = c + f.material;
    if (!mats.has(key))
      mats.set(
        key,
        new T.MeshStandardMaterial({
          color: c,
          metalness: f.material === "brass" ? 0.65 : 0,
          roughness: f.material === "clay" ? 0.84 : 0.25,
        }),
      );
    const m = new T.Mesh(round ? ball : cube, mats.get(key));
    g.add(m);
    m.position.set(x, y, z);
    m.scale.set(w, h, d);
    return m;
  }
  const edge = f.pose === "edge",
    sit = edge || f.pose === "sitting",
    lying = f.pose === "reclining",
    gold = "#efbf6a",
    shoe = "#422b28";
  const hips = group(root, 0, sit ? 0.074 : lying ? 0.145 : 0.324, 0);
  if (lying) {
    hips.rotation.z = -Math.PI / 2;
    hips.position.x = -0.12;
  }
  const torso = group(hips, 0, 0, 0);
  if (f.pose === "leaning") torso.rotation.z = 0.32;
  piece(torso, f.cloth, 0, 0.115, 0, 0.255, 0.33, 0.2);
  if (f.outfit === "dress") piece(torso, f.cloth, 0, 0.01, 0, 0.35, 0.19, 0.25);
  if (f.outfit === "coat")
    for (const y of [0.04, 0.11, 0.18])
      piece(torso, gold, 0, y, 0.1, 0.026, 0.026, 0.018);
  for (let i = 0; i < 4; i++) {
    if (f.texture === "stripes")
      piece(torso, gold, 0, 0.04 + i * 0.045, 0, 0.26, 0.013, 0.21);
    if (f.texture === "dots")
      piece(
        torso,
        gold,
        i % 2 ? 0.055 : -0.055,
        0.04 + i * 0.045,
        0.092,
        0.03,
        0.03,
        0.02,
      );
  }
  const head = group(torso, 0, 0.401, 0);
  head.scale.setScalar(f.style === "chibi" ? 1.28 : 1);
  piece(head, f.skin, 0, 0, 0, 0.31, 0.315, 0.291);
  if (f.haircut !== "bald")
    piece(head, f.hair, 0, 0.093, -0.01, 0.332, 0.166, 0.314);
  if (f.haircut === "bun")
    piece(head, f.hair, 0, 0.173, -0.061, 0.14, 0.14, 0.14);
  if (f.haircut === "bob")
    piece(head, f.hair, 0, -0.012, -0.077, 0.35, 0.36, 0.21);
  if (f.accessory === "hat") {
    piece(head, shoe, 0, 0.143, 0, 0.43, 0.042, 0.42);
    piece(head, shoe, 0, 0.194, 0, 0.29, 0.129, 0.28);
  }
  if (f.accessory === "scarf")
    piece(torso, gold, 0, 0.254, 0, 0.29, 0.094, 0.26);
  for (const side of [-1, 1]) {
    if (f.accessory === "glasses")
      piece(head, shoe, side * 0.061, 0, 0.134, 0.112, 0.085, 0.031);
    piece(
      head,
      f.eyes,
      side * 0.061,
      0,
      0.151,
      0.036,
      f.expression === "wink" && side === 1 ? 0.01 : 0.052,
      0.022,
    );
    piece(head, "#d5796e", side * 0.091, -0.041, 0.116, 0.047, 0.022, 0.016);
    piece(
      head,
      shoe,
      side * 0.018,
      -0.062,
      0.134,
      0.046,
      0.011,
      0.012,
    ).rotation.z =
      side *
      (f.expression === "neutral"
        ? 0
        : f.expression === "frown"
          ? -0.46
          : 0.46);
    const leg = group(hips, side * 0.066, 0, 0);
    leg.rotation.z = side * rad * (side === 1 ? f.leftLeg : f.rightLeg);
    const bent = sit || lying;
    piece(
      leg,
      "#354457",
      0,
      bent ? 0 : -0.073,
      bent ? 0.083 : 0,
      0.104,
      bent ? 0.105 : 0.201,
      bent ? 0.25 : 0.113,
    );
    const knee = group(leg, 0, bent ? 0 : -0.15, bent ? 0.172 : 0);
    if ((sit && !edge) || lying) knee.rotation.x = -Math.PI / 2;
    piece(
      knee,
      "#354457",
      0,
      edge ? -0.125 : -0.071,
      0,
      0.098,
      edge ? 0.28 : 0.178,
      0.103,
    );
    piece(knee, shoe, 0, edge ? -0.247 : -0.14, 0.022, 0.109, 0.068, 0.155);
    const arm = group(torso, side * 0.133, 0.213, 0);
    arm.rotation.x = -rad * (side === 1 ? f.leftArm : f.rightArm);
    piece(arm, f.cloth, 0, -0.09, 0, 0.097, 0.238, 0.11);
    piece(arm, f.skin, 0, -0.206, 0, 0.089, 0.09, 0.09);
    if (side === 1 && f.prop === "book") {
      piece(arm, "#405842", 0, -0.21, 0.063, 0.16, 0.194, 0.055, false);
      piece(arm, gold, 0, -0.175, 0.092, 0.11, 0.009, 0.009, false);
    }
    if (side === 1 && f.prop === "flower") {
      piece(arm, "#397143", 0, -0.155, 0.045, 0.015, 0.23, 0.015, false);
      for (let i = 0; i < 6; i++)
        piece(
          arm,
          "#cb606c",
          0.04 * Math.cos(i),
          -0.04 + 0.04 * Math.sin(i),
          0.05,
          0.054,
          0.054,
          0.045,
        );
      piece(arm, gold, 0, -0.04, 0.069, 0.052, 0.052, 0.03);
    }
  }
  root.scale.setScalar(f.size / 100);
  root.rotation.y = rad * (edge ? Math.max(-32, Math.min(32, f.turn)) : f.turn);
  root.position.set(
    f.x / 100,
    f.row === "middle" ? -0.254 : -1.214,
    edge ? 0.47 : 0,
  );
  return root;
}
