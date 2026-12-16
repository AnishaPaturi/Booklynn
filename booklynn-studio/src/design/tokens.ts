export type ThemeMode = "light" | "dark";

export const LIGHT_PALETTE = {
  mode: "light" as const,
  canvas: "#F4EFE6",
  surface: "#FBF8F3",
  recessed: "#EAE2D3",
  border: "#D8CBB7",
  heading: "#241812",
  body: "#3A2A22",
  meta: "#7A685A",
  shelfWood: "#7A4E2E",
  shelfWoodMin: "#6E472B",
  shelfWoodMax: "#8C5A37",
  shelfUnderside: "#4A2E1B",
  brass: "#C29B47",
  oxblood: "#6B2D25",
  forestGreen: "#384F3E",
  waxSeal: "#7A2E24",
  sage: "#A8B5A2",
  terracotta: "#C58F7C",
  sepia: "#E6D4B3",
  readerSage: "#DDE4D5",
  success: "#2F5D42",
  warning: "#A66A1F",
  danger: "#8F2D24",
  info: "#3C5C74",
};

export const DARK_PALETTE = {
  mode: "dark" as const,
  canvas: "#18120F",
  surface: "#241B16",
  recessed: "#1F1713",
  border: "#3A2C24",
  heading: "#F3ECE1",
  body: "#D8CEC0",
  meta: "#9A8C7C",
  shelfWood: "#362216",
  shelfWoodMin: "#2C1B11",
  shelfWoodMax: "#4E3322",
  shelfUnderside: "#1E120B",
  brass: "#B88E38",
  oxblood: "#A84438",
  forestGreen: "#6D8C74",
  waxSeal: "#A84438",
  sage: "#84947F",
  terracotta: "#C58F7C",
  sepia: "#3E3224",
  readerSage: "#242D24",
  success: "#6D8C74",
  warning: "#D49B4B",
  danger: "#C95A4E",
  info: "#6D93B0",
};

export type Palette = typeof LIGHT_PALETTE | typeof DARK_PALETTE;

export function getPalette(dark: boolean): Palette {
  return dark ? DARK_PALETTE : LIGHT_PALETTE;
}

export const RADII = {
  card: 24,
  feature: 30,
  compact: 14,
  pill: 999,
} as const;

export const ANIMATION_MS = {
  buttonPress: 125,
  switchToggle: 150,
  selection: 200,
  screenTransition: 280,
  bottomSheet: 320,
  cardExpansion: 260,
  materialTransition: 450,
  bookMove: 450,
  cameraReveal: 1100,
  milestoneCinematic: 2200,
} as const;

export const READER_APPEARANCES = {
  white: { id: "white", label: "White", bg: "#FFFFFF", text: "#1E1A17", meta: "#6B625B" },
  warm_parchment: { id: "warm_parchment", label: "Warm Parchment", bg: "#FBF8F3", text: "#2A1F18", meta: "#7A685A" },
  vintage_sepia: { id: "vintage_sepia", label: "Vintage Sepia", bg: "#E6D4B3", text: "#2D2116", meta: "#6E5A46" },
  evening_library: { id: "evening_library", label: "Evening Library", bg: "#241B16", text: "#E8DED0", meta: "#9A8C7C" },
  amoled: { id: "amoled", label: "AMOLED", bg: "#080808", text: "#E0DAD0", meta: "#8C847B" },
  soft_sage: { id: "soft_sage", label: "Soft Sage", bg: "#DDE4D5", text: "#1F2B21", meta: "#536355" },
} as const;

export const HIGHLIGHT_COLORS = [
  { key: "yellow", defaultLabel: "Favourite", hex: "#E8C547", bg: "rgba(232,197,71,0.28)" },
  { key: "rose", defaultLabel: "Romantic", hex: "#C58F7C", bg: "rgba(197,143,124,0.28)" },
  { key: "sage", defaultLabel: "Important", hex: "#6D8C74", bg: "rgba(109,140,116,0.28)" },
  { key: "blue", defaultLabel: "World-building", hex: "#5C7C99", bg: "rgba(92,124,153,0.26)" },
  { key: "lavender", defaultLabel: "Emotional", hex: "#947EB0", bg: "rgba(148,126,176,0.26)" },
  { key: "peach", defaultLabel: "Dialogue", hex: "#D4956A", bg: "rgba(212,149,106,0.28)" },
] as const;
