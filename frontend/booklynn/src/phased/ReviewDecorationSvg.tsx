import React from "react";
import Svg, { Circle, Ellipse, G, Line, Path, Polygon, Rect } from "react-native-svg";
import type { ReviewDecorationMotif } from "./types";

type Props = {
  motif: ReviewDecorationMotif;
  color: string;
  size?: number;
};

export function ReviewDecorationSvg({ motif, color, size = 48 }: Props) {
  switch (motif) {
    case "heart":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path
            d="M32 54 C14 40 6 28 11 18 C15 10 25 10 32 19 C39 10 49 10 53 18 C58 28 50 40 32 54 Z"
            fill={color}
            opacity={0.85}
          />
          <Path
            d="M32 50 C17 38 11 28 15 20"
            stroke="#FFFFFF"
            strokeWidth={1.6}
            fill="none"
            opacity={0.5}
          />
        </Svg>
      );
    case "flask":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path
            d="M24 10 L40 10 M27 10 L27 24 L13 48 C11 52 14 56 18 56 L46 56 C50 56 53 52 51 48 L37 24 L37 10"
            stroke={color}
            strokeWidth={2.5}
            fill="none"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <Path d="M18 42 L46 42 L50 50 C50 52 48 54 45 54 L19 54 C16 54 14 52 14 50 Z" fill={color} opacity={0.35} />
          <Circle cx="28" cy="46" r="2" fill={color} />
          <Circle cx="36" cy="49" r="1.5" fill={color} />
        </Svg>
      );
    case "atom":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Circle cx="32" cy="32" r="4" fill={color} />
          <Ellipse cx="32" cy="32" rx="22" ry="9" stroke={color} strokeWidth={2} fill="none" />
          <G transform="rotate(60 32 32)">
            <Ellipse cx="32" cy="32" rx="22" ry="9" stroke={color} strokeWidth={2} fill="none" />
          </G>
          <G transform="rotate(120 32 32)">
            <Ellipse cx="32" cy="32" rx="22" ry="9" stroke={color} strokeWidth={2} fill="none" />
          </G>
        </Svg>
      );
    case "dragon":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path
            d="M12 46 C18 36 22 22 34 16 C38 14 45 13 50 18 C46 21 44 25 48 28 C41 28 36 32 34 40 C38 44 46 44 52 38 C46 50 32 54 20 50 L12 56 Z"
            fill={color}
          />
          <Path d="M22 28 C14 18 8 18 6 24 C12 28 16 32 22 34 Z" fill={color} opacity={0.7} />
        </Svg>
      );
    case "celestial_stars":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Polygon points="28,8 31,20 43,23 31,26 28,38 25,26 13,23 25,20" fill={color} />
          <Polygon points="48,32 50,39 57,41 50,43 48,50 46,43 39,41 46,39" fill={color} opacity={0.85} />
          <Circle cx="16" cy="44" r="2.2" fill={color} opacity={0.75} />
        </Svg>
      );
    case "crescent_moon":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path
            d="M40 10 C24 12 14 26 18 42 C21 52 32 58 44 54 C32 52 26 42 28 30 C30 20 35 14 40 10 Z"
            fill={color}
          />
          <Polygon points="46,18 47.5,22 52,23 47.5,24 46,28 44.5,24 40,23 44.5,22" fill={color} />
        </Svg>
      );
    case "mountains":
      return (
        <Svg width={size * 1.4} height={size} viewBox="0 0 96 64">
          <Polygon points="6,56 30,18 54,56" fill={color} opacity={0.55} />
          <Polygon points="34,56 60,12 88,56" fill={color} opacity={0.8} />
          <Path d="M52 25 L60 12 L68 25 L63 22 L60 26 L56 22 Z" fill="#FFFFFF" opacity={0.5} />
        </Svg>
      );
    case "pressed_flower":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path d="M32 56 L32 30" stroke={color} strokeWidth={2.2} />
          <Circle cx="32" cy="18" r="6" fill={color} opacity={0.75} />
          <Circle cx="22" cy="24" r="6" fill={color} opacity={0.75} />
          <Circle cx="42" cy="24" r="6" fill={color} opacity={0.75} />
          <Circle cx="26" cy="33" r="5.5" fill={color} opacity={0.75} />
          <Circle cx="38" cy="33" r="5.5" fill={color} opacity={0.75} />
          <Circle cx="32" cy="26" r="4.5" fill="#C29B47" />
        </Svg>
      );
    case "botanical_sprig":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path d="M14 54 C22 40 34 26 50 12" stroke={color} strokeWidth={2.2} fill="none" />
          <Ellipse cx="24" cy="38" rx="7" ry="3.5" transform="rotate(-35 24 38)" fill={color} opacity={0.8} />
          <Ellipse cx="34" cy="30" rx="7" ry="3.5" transform="rotate(20 34 30)" fill={color} opacity={0.8} />
          <Ellipse cx="38" cy="22" rx="6" ry="3" transform="rotate(-40 38 22)" fill={color} opacity={0.8} />
          <Ellipse cx="46" cy="18" rx="5.5" ry="3" transform="rotate(15 46 18)" fill={color} opacity={0.8} />
        </Svg>
      );
    case "wax_seal":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Circle cx="32" cy="32" r="24" fill={color} />
          <Circle cx="32" cy="32" r="18" fill="none" stroke="#FBF8F3" strokeWidth={1.5} strokeDasharray="3 2" opacity={0.7} />
          <Polygon points="32,18 35,27 44,27 37,32 39,41 32,36 25,41 27,32 20,27 29,27" fill="#FBF8F3" opacity={0.85} />
        </Svg>
      );
    case "ribbon":
      return (
        <Svg width={size * 1.4} height={size * 0.7} viewBox="0 0 96 42">
          <Path d="M6 8 L90 8 L82 21 L90 34 L6 34 L14 21 Z" fill={color} opacity={0.85} />
          <Line x1="16" y1="13" x2="80" y2="13" stroke="#FFFFFF" strokeWidth={1} opacity={0.5} />
        </Svg>
      );
    case "brush_stroke":
      return (
        <Svg width={size * 1.6} height={size * 0.6} viewBox="0 0 120 40">
          <Path
            d="M4 22 C24 10 56 12 114 17 C110 27 88 30 60 28 C34 27 14 31 4 22 Z"
            fill={color}
            opacity={0.75}
          />
        </Svg>
      );
    case "antique_letter":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Rect x="10" y="16" width="44" height="32" rx="2" fill="#F4E7CE" stroke={color} strokeWidth={2} />
          <Path d="M10 16 L32 34 L54 16" fill="none" stroke={color} strokeWidth={2} />
          <Circle cx="32" cy="34" r="4.5" fill="#7A2E24" />
        </Svg>
      );
    case "handwritten_arrow":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path d="M10 44 C22 24 36 18 52 22" stroke={color} strokeWidth={2.4} fill="none" strokeLinecap="round" />
          <Path d="M44 14 L54 22 L43 29" stroke={color} strokeWidth={2.4} fill="none" strokeLinecap="round" strokeLinejoin="round" />
        </Svg>
      );
    case "fantasy_sword":
      return (
        <Svg width={size} height={size} viewBox="0 0 64 64">
          <Path d="M32 6 L36 14 L34 42 L30 42 L28 14 Z" fill={color} />
          <Rect x="20" y="42" width="24" height="4" rx="2" fill={color} />
          <Rect x="30" y="46" width="4" height="10" fill={color} />
          <Circle cx="32" cy="57" r="3" fill={color} />
        </Svg>
      );
    case "gothic_flourish":
    default:
      return (
        <Svg width={size * 1.3} height={size * 0.7} viewBox="0 0 96 44">
          <Path
            d="M8 22 C20 8 34 8 48 22 C62 36 76 36 88 22"
            stroke={color}
            strokeWidth={2.2}
            fill="none"
          />
          <Circle cx="48" cy="22" r="4" fill={color} />
        </Svg>
      );
  }
}
