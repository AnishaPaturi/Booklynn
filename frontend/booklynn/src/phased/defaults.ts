import type {
  AmbientSoundId,
  EnvironmentPresetId,
  HighlightColorKey,
  PaperThemeId,
  ReaderPreferences,
} from "./types";

export const PAPER_THEMES: Record<
  PaperThemeId,
  {
    name: string;
    bg: string;
    text: string;
    meta: string;
    border: string;
    accent: string;
    isDark: boolean;
  }
> = {
  clean_white: {
    name: "Clean White",
    bg: "#FFFFFF",
    text: "#241812",
    meta: "#6D5D50",
    border: "#E5DDD0",
    accent: "#6B2D25",
    isDark: false,
  },
  warm_parchment: {
    name: "Warm Parchment",
    bg: "#F8F2E4",
    text: "#2B1E17",
    meta: "#7A685A",
    border: "#DFD2BC",
    accent: "#6B2D25",
    isDark: false,
  },
  vintage_sepia: {
    name: "Vintage Sepia",
    bg: "#EFE3CA",
    text: "#35251B",
    meta: "#765F4D",
    border: "#D2BE9C",
    accent: "#7A4E2E",
    isDark: false,
  },
  evening_library: {
    name: "Evening Library",
    bg: "#1E1612",
    text: "#E6DDD0",
    meta: "#A39382",
    border: "#3B2D25",
    accent: "#C29B47",
    isDark: true,
  },
  amoled_black: {
    name: "AMOLED Black",
    bg: "#070605",
    text: "#E4DCD0",
    meta: "#9A8C7C",
    border: "#26201B",
    accent: "#B88E38",
    isDark: true,
  },
  soft_sage: {
    name: "Soft Sage",
    bg: "#E9EFE8",
    text: "#1E2B22",
    meta: "#5C6F61",
    border: "#C9D6C8",
    accent: "#384F3E",
    isDark: false,
  },
  custom: {
    name: "Custom",
    bg: "#FBF8F3",
    text: "#241812",
    meta: "#7A685A",
    border: "#D8CBB7",
    accent: "#6B2D25",
    isDark: false,
  },
};

export const HIGHLIGHT_SWATCHES: Record<
  HighlightColorKey,
  { name: string; hex: string; border: string; defaultMeaning: string }
> = {
  YELLOW: {
    name: "Yellow",
    hex: "#F6E27F",
    border: "#C9A832",
    defaultMeaning: "Important information",
  },
  ROSE: {
    name: "Rose",
    hex: "#F2B8C6",
    border: "#C46B82",
    defaultMeaning: "Romantic moments",
  },
  SAGE: {
    name: "Sage",
    hex: "#B9D8BE",
    border: "#5E8B66",
    defaultMeaning: "World-building",
  },
  BLUE: {
    name: "Blue",
    hex: "#B8D4EE",
    border: "#4F7CA8",
    defaultMeaning: "Favourite passages",
  },
  LAVENDER: {
    name: "Lavender",
    hex: "#D7C5EE",
    border: "#8061AE",
    defaultMeaning: "Emotional moments",
  },
  PEACH: {
    name: "Peach",
    hex: "#F7CCB0",
    border: "#C77D4E",
    defaultMeaning: "Memorable dialogue",
  },
};

export const ENVIRONMENT_PRESETS: Record<
  Exclude<EnvironmentPresetId, "custom">,
  {
    name: string;
    subtitle: string;
    deskMaterial: ReaderPreferences["deskMaterial"];
    deskColor: string;
    lampStyle: ReaderPreferences["lampStyle"];
    lightIntensity: number;
    lightTemperature: number;
    ambientIntensity: number;
    paperTheme: PaperThemeId;
    ambientSound: AmbientSoundId;
    objects: ReaderPreferences["deskObjects"];
  }
> = {
  vintage_library: {
    name: "Vintage Library",
    subtitle: "Walnut desk, antique brass reading lamp & warm study glow",
    deskMaterial: "walnut",
    deskColor: "#5C3A21",
    lampStyle: "brass_banker",
    lightIntensity: 80,
    lightTemperature: 3100,
    ambientIntensity: 62,
    paperTheme: "warm_parchment",
    ambientSound: "fireplace",
    objects: [
      { id: "v-lamp", kind: "lamp", label: "Brass Lamp", x: -1.42, z: -0.58, scale: 1, rotation: 25 },
      { id: "v-candle", kind: "candle", label: "Taper Candle", x: 1.38, z: -0.45, scale: 0.95, rotation: 0 },
      { id: "v-ornament", kind: "ornament", label: "Brass Compass", x: 1.48, z: 0.35, scale: 0.9, rotation: -18 },
    ],
  },
  midnight_study: {
    name: "Midnight Study",
    subtitle: "Dark mahogany, candlelight & hushed evening atmosphere",
    deskMaterial: "mahogany",
    deskColor: "#3A1E18",
    lampStyle: "candle_sconce",
    lightIntensity: 56,
    lightTemperature: 2550,
    ambientIntensity: 28,
    paperTheme: "evening_library",
    ambientSound: "rain",
    objects: [
      { id: "m-candle1", kind: "candle", label: "Pillar Candle", x: -1.35, z: -0.45, scale: 1.05, rotation: 0 },
      { id: "m-candle2", kind: "candle", label: "Votive", x: 1.36, z: -0.5, scale: 0.85, rotation: 15 },
      { id: "m-companion", kind: "companion", label: "Sleeping Cat", x: 1.45, z: 0.25, scale: 1, rotation: -30 },
    ],
  },
  botanical_retreat: {
    name: "Botanical Retreat",
    subtitle: "Antique oak, trailing ferns & crisp daylight calm",
    deskMaterial: "oak",
    deskColor: "#8C5A37",
    lampStyle: "modern_arch",
    lightIntensity: 88,
    lightTemperature: 4900,
    ambientIntensity: 78,
    paperTheme: "soft_sage",
    ambientSound: "forest",
    objects: [
      { id: "b-plant1", kind: "plant", label: "Reading Fern", x: -1.42, z: -0.45, scale: 1.1, rotation: 10 },
      { id: "b-plant2", kind: "plant", label: "Olive Sprig", x: 1.42, z: -0.48, scale: 0.95, rotation: -22 },
      { id: "b-ornament", kind: "ornament", label: "Pressed Terrarium", x: 1.44, z: 0.34, scale: 0.9, rotation: 12 },
    ],
  },
  fantasy_library: {
    name: "Fantasy Library",
    subtitle: "Carved walnut, glowing candles, relics & literary figurine",
    deskMaterial: "walnut",
    deskColor: "#4A2E1B",
    lampStyle: "candle_sconce",
    lightIntensity: 70,
    lightTemperature: 2700,
    ambientIntensity: 45,
    paperTheme: "vintage_sepia",
    ambientSound: "wind",
    objects: [
      { id: "f-candle", kind: "candle", label: "Candelabra", x: -1.4, z: -0.52, scale: 1.1, rotation: 0 },
      { id: "f-ornament", kind: "ornament", label: "Astral Astrolabe", x: -1.42, z: 0.32, scale: 1, rotation: 30 },
      { id: "f-figurine", kind: "figurine", label: "Literary Figurine", x: 1.38, z: -0.18, scale: 1.05, rotation: -28 },
    ],
  },
  minimal_room: {
    name: "Minimal Reading Room",
    subtitle: "Clean timber surface & distraction-free illumination",
    deskMaterial: "linen",
    deskColor: "#C8B89E",
    lampStyle: "none",
    lightIntensity: 84,
    lightTemperature: 4300,
    ambientIntensity: 82,
    paperTheme: "clean_white",
    ambientSound: "silence",
    objects: [],
  },
};

export const READING_PRESETS: Record<
  string,
  Partial<ReaderPreferences>
> = {
  "Morning Reading": {
    activePresetName: "Morning Reading",
    paperTheme: "warm_parchment",
    fontFamily: "Newsreader",
    fontSize: 18,
    lineSpacing: 1.55,
    environmentPreset: "botanical_retreat",
    lightIntensity: 88,
    lightTemperature: 4800,
    ambientSound: "forest",
    distractionFreeEnv: false,
  },
  "Night Reading": {
    activePresetName: "Night Reading",
    paperTheme: "evening_library",
    fontFamily: "Literata",
    fontSize: 18,
    lineSpacing: 1.6,
    environmentPreset: "midnight_study",
    lightIntensity: 55,
    lightTemperature: 2500,
    ambientSound: "rain",
    distractionFreeEnv: false,
  },
  "Immersive Reading": {
    activePresetName: "Immersive Reading",
    preferredMode: "immersive",
    paperTheme: "vintage_sepia",
    fontFamily: "EB Garamond",
    fontSize: 18,
    lineSpacing: 1.55,
    environmentPreset: "vintage_library",
    distractionFreeEnv: false,
    pageTurnSound: true,
    hapticFeedback: true,
  },
  "Distraction-Free Reading": {
    activePresetName: "Distraction-Free Reading",
    preferredMode: "conventional",
    distractionFreeEnv: true,
    paperTheme: "clean_white",
    ambientSound: "silence",
    pageMargins: 30,
  },
  "Large Text Reading": {
    activePresetName: "Large Text Reading",
    fontFamily: "Lora",
    fontSize: 25,
    lineSpacing: 1.75,
    letterSpacing: 0.4,
    paragraphSpacing: 18,
    layoutMode: "single",
  },
};

export const DEFAULT_READER_PREFERENCES: ReaderPreferences = {
  fontFamily: "Newsreader",
  fontSize: 18,
  fontWeight: "400",
  lineSpacing: 1.58,
  letterSpacing: 0,
  paragraphSpacing: 14,
  pageMargins: 24,
  textAlign: "left",
  paragraphIndent: false,
  publisherStyles: true,
  readingDirection: "auto",
  layoutMode: "auto",
  paperTheme: "warm_parchment",
  paperTextureIntensity: 35,
  customBgColor: "#FBF8F3",
  customTextColor: "#241812",
  preferredMode: "conventional",
  skipOpeningAnimation: false,
  pageTurnSound: true,
  hapticFeedback: true,
  renderQuality: "balanced",
  distractionFreeEnv: false,
  environmentPreset: "vintage_library",
  deskMaterial: "walnut",
  deskColor: "#5C3A21",
  lampStyle: "brass_banker",
  lightIntensity: 80,
  lightTemperature: 3100,
  ambientIntensity: 62,
  shadowsEnabled: true,
  cameraAngle: 0,
  bookOffsetX: 0,
  bookTilt: 8,
  deskObjects: ENVIRONMENT_PRESETS.vintage_library.objects,
  usePhaseCFigurine: true,
  ambientSound: "silence",
  ambientVolume: 45,
  ambientDuckOnNarration: true,
  highlightLabels: {
    YELLOW: HIGHLIGHT_SWATCHES.YELLOW.defaultMeaning,
    ROSE: HIGHLIGHT_SWATCHES.ROSE.defaultMeaning,
    SAGE: HIGHLIGHT_SWATCHES.SAGE.defaultMeaning,
    BLUE: HIGHLIGHT_SWATCHES.BLUE.defaultMeaning,
    LAVENDER: HIGHLIGHT_SWATCHES.LAVENDER.defaultMeaning,
    PEACH: HIGHLIGHT_SWATCHES.PEACH.defaultMeaning,
  },
  activePresetName: "Morning Reading",
  aiConsentGranted: false,
};

export function resolvePaperColors(prefs: ReaderPreferences) {
  if (prefs.paperTheme === "custom") {
    return {
      name: "Custom",
      bg: prefs.customBgColor || "#FBF8F3",
      text: prefs.customTextColor || "#241812",
      meta: "#7A685A",
      border: "#D8CBB7",
      accent: "#6B2D25",
      isDark: false,
    };
  }
  return PAPER_THEMES[prefs.paperTheme] || PAPER_THEMES.warm_parchment;
}

export function resolveFontFamily(name: ReaderPreferences["fontFamily"]): string {
  switch (name) {
    case "EB Garamond":
      return "ReaderGaramond";
    case "Lora":
      return "ReaderLora";
    case "Literata":
      return "ReaderLiterata";
    case "Inter":
      return "Body";
    case "OpenDyslexic":
      return "OpenDyslexic, Verdana, sans-serif";
    case "Newsreader":
    default:
      return "ReaderNewsreader";
  }
}

export function getContrastRatio(hex1: string, hex2: string): number {
  const lum = (hex: string) => {
    const clean = hex.replace("#", "");
    if (clean.length !== 6) return 0.5;
    const rgb = [0, 2, 4].map((i) => {
      const c = parseInt(clean.slice(i, i + 2), 16) / 255;
      return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
  };
  const l1 = lum(hex1);
  const l2 = lum(hex2);
  const brightest = Math.max(l1, l2);
  const darkest = Math.min(l1, l2);
  return Number(((brightest + 0.05) / (darkest + 0.05)).toFixed(2));
}
