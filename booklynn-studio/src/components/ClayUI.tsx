import React from "react";
import type { RecordOrigin, SyncState } from "../models/types";

export const ClayCard: React.FC<{
  children: React.ReactNode;
  feature?: boolean;
  style?: React.CSSProperties;
  className?: string;
}> = ({ children, feature, style, className = "" }) => (
  <div className={`${feature ? "clay-feature" : "clay-card"} ${className}`} style={{ padding: feature ? 24 : 20, ...style }}>
    {children}
  </div>
);

export const SectionHeader: React.FC<{
  title: string;
  subtitle?: string;
  screenNumber?: number;
  right?: React.ReactNode;
}> = ({ title, subtitle, screenNumber, right }) => (
  <div
    style={{
      display: "flex",
      flexWrap: "wrap",
      alignItems: "flex-end",
      justifyContent: "space-between",
      gap: 12,
      marginBottom: 18,
    }}
  >
    <div>
      {screenNumber !== undefined && (
        <div
          className="font-mono-meta"
          style={{ fontSize: 11, color: "var(--brass)", letterSpacing: "0.08em", textTransform: "uppercase", marginBottom: 4 }}
        >
          Screen {screenNumber} of 71
        </div>
      )}
      <h1 className="font-serif" style={{ margin: 0, fontSize: "clamp(24px, 3vw, 32px)", color: "var(--text-heading)", lineHeight: 1.15 }}>
        {title}
      </h1>
      {subtitle && (
        <p className="font-italic-quote" style={{ margin: "6px 0 0", fontSize: 15, color: "var(--text-meta)" }}>
          {subtitle}
        </p>
      )}
    </div>
    {right && <div style={{ display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>{right}</div>}
  </div>
);

export const ProvenanceBadge: React.FC<{ origin: RecordOrigin }> = ({ origin }) => (
  <span
    style={{
      display: "inline-flex",
      alignItems: "center",
      gap: 4,
      padding: "2px 9px",
      borderRadius: 999,
      fontSize: 11,
      fontWeight: 600,
      background: origin === "sample" ? "rgba(194,155,71,0.18)" : "rgba(56,79,62,0.18)",
      color: origin === "sample" ? "var(--brass)" : "var(--forest)",
      border: `1px solid ${origin === "sample" ? "rgba(194,155,71,0.35)" : "rgba(56,79,62,0.35)"}`,
    }}
  >
    {origin === "sample" ? "Sample Record" : "Your Record"}
  </span>
);

export const SyncStatusPill: React.FC<{ state: SyncState; onClick?: () => void }> = ({ state, onClick }) => {
  const tone =
    state === "Synced"
      ? "var(--forest)"
      : state === "Sync failed" || state === "Review conflict"
        ? "var(--oxblood)"
        : "var(--brass)";
  return (
    <button
      type="button"
      onClick={onClick}
      className="clay-chip"
      style={{ fontSize: 12, padding: "4px 12px", minHeight: 32, borderColor: tone }}
      title="Open Backup, Recovery & Synchronization (Screen 62)"
    >
      <span style={{ width: 8, height: 8, borderRadius: 999, background: tone, display: "inline-block" }} />
      <span>{state}</span>
    </button>
  );
};

export const WaxSealBadge: React.FC<{ label?: string; size?: number }> = ({ label = "✓", size = 34 }) => (
  <span className="wax-seal" style={{ width: size, height: size, fontSize: Math.round(size * 0.42) }} aria-label="Completed seal">
    {label}
  </span>
);

export const EmptySanctuaryState: React.FC<{
  title: string;
  actionLabel?: string;
  onAction?: () => void;
}> = ({ title, actionLabel, onAction }) => (
  <ClayCard style={{ textAlign: "center", padding: "36px 24px" }}>
    <p className="font-italic-quote" style={{ fontSize: 19, color: "var(--text-heading)", margin: "0 0 16px" }}>
      “{title}”
    </p>
    {actionLabel && onAction && (
      <button type="button" className="clay-btn clay-btn-primary" onClick={onAction}>
        {actionLabel}
      </button>
    )}
  </ClayCard>
);

export const StarRatingDisplay: React.FC<{
  rating: number;
  editable?: boolean;
  onChange?: (val: number) => void;
}> = ({ rating, editable, onChange }) => {
  const values = [0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5];
  if (!editable) {
    return (
      <span className="font-mono-meta" style={{ fontSize: 13, color: "var(--brass)" }} aria-label={`${rating} out of 5 stars`}>
        {"★".repeat(Math.floor(rating))}
        {rating % 1 >= 0.5 ? "½" : ""} ({rating.toFixed(1)})
      </span>
    );
  }
  return (
    <div style={{ display: "flex", gap: 4, flexWrap: "wrap", alignItems: "center" }}>
      {values.map((v) => (
        <button
          key={v}
          type="button"
          className={`clay-chip ${rating === v ? "active" : ""}`}
          style={{ minHeight: 30, padding: "2px 9px", fontSize: 12 }}
          onClick={() => onChange?.(v)}
        >
          {v}★
        </button>
      ))}
    </div>
  );
};
