import React from "react";
import type { AvatarDefinition } from "../models/sampleData";

const FRAME_COLORS: Record<string, string> = {
  "Antique Brass": "#C29B47",
  Botanical: "#384F3E",
  Celestial: "#3C5C74",
  "Royal Oxblood": "#6B2D25",
  Achievement: "#B88E38",
};

/**
 * Original illustrated SVG animal & fantasy avatar portraits (zero emoji placeholders).
 */
export const AvatarPortraitSvg: React.FC<{
  avatar: AvatarDefinition;
  size?: number;
  frame?: string;
}> = ({ avatar, size = 76, frame = "Antique Brass" }) => {
  const ring = FRAME_COLORS[frame] || "#C29B47";
  const isPointedEars = ["fox", "cat", "wolf", "lynx", "redpanda", "dragon"].includes(avatar.species);
  const isLongEars = avatar.species === "rabbit" || avatar.species === "deer";
  const isWinged = avatar.species === "owl" || avatar.species === "raven" || avatar.species === "swan" || avatar.species === "phoenix";

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 120 120"
      role="img"
      aria-label={`${avatar.name} — ${avatar.archetype}`}
      style={{ borderRadius: 999, flexShrink: 0 }}
    >
      <defs>
        <radialGradient id={`bg-${avatar.id}`} cx="35%" cy="30%">
          <stop offset="0%" stopColor={avatar.secondary} />
          <stop offset="100%" stopColor={avatar.primary} stopOpacity="0.35" />
        </radialGradient>
      </defs>
      <circle cx="60" cy="60" r="56" fill={`url(#bg-${avatar.id})`} stroke={ring} strokeWidth="5" />
      <circle cx="60" cy="60" r="50" fill="none" stroke={ring} strokeOpacity="0.4" strokeWidth="1.5" />

      {/* Ears / Horns / Crown */}
      {isPointedEars && (
        <>
          <polygon points="30,48 36,20 50,38" fill={avatar.primary} />
          <polygon points="90,48 84,20 70,38" fill={avatar.primary} />
          <polygon points="34,44 37,26 46,38" fill={avatar.secondary} />
          <polygon points="86,44 83,26 74,38" fill={avatar.secondary} />
        </>
      )}
      {isLongEars && (
        <>
          <ellipse cx="42" cy="26" rx="7" ry="18" transform="rotate(-12 42 26)" fill={avatar.primary} />
          <ellipse cx="78" cy="26" rx="7" ry="18" transform="rotate(12 78 26)" fill={avatar.primary} />
        </>
      )}
      {isWinged && (
        <>
          <path d="M22 68 Q34 40 46 52" fill={avatar.primary} opacity="0.7" />
          <path d="M98 68 Q86 40 74 52" fill={avatar.primary} opacity="0.7" />
        </>
      )}

      {/* Shoulders / Scarf / Cloak */}
      <path d="M26 106 Q60 78 94 106 Z" fill={avatar.accent} />

      {/* Head */}
      <circle cx="60" cy="60" r="27" fill={avatar.primary} />
      <ellipse cx="60" cy="68" rx="19" ry="15" fill={avatar.secondary} />

      {/* Eyes */}
      <circle cx="49" cy="56" r="3.6" fill="#241812" />
      <circle cx="71" cy="56" r="3.6" fill="#241812" />
      <circle cx="50" cy="54.8" r="1.2" fill="#FBF8F3" />
      <circle cx="72" cy="54.8" r="1.2" fill="#FBF8F3" />

      {/* Spectacles or Monocle */}
      {avatar.accessory === "spectacles" && (
        <g stroke="#C29B47" strokeWidth="2" fill="none">
          <circle cx="49" cy="56" r="7" />
          <circle cx="71" cy="56" r="7" />
          <line x1="56" y1="56" x2="64" y2="56" />
        </g>
      )}
      {avatar.accessory === "monocle" && (
        <circle cx="71" cy="56" r="7.5" stroke="#C29B47" strokeWidth="2" fill="none" />
      )}

      {/* Nose & gentle smile */}
      <ellipse cx="60" cy="66" rx="4" ry="2.6" fill="#241812" />
      <path d="M55 72 Q60 76 65 72" stroke="#241812" strokeWidth="1.8" fill="none" strokeLinecap="round" />

      {/* Mini open book motif */}
      <path d="M46 95 L60 99 L74 95 L74 105 L60 109 L46 105 Z" fill="#FBF8F3" stroke="#C29B47" strokeWidth="1.5" />
    </svg>
  );
};
