import React, { useRef, useState } from "react";
import {
  PanResponder,
  Pressable,
  Text,
  View,
} from "react-native";
import type { Book } from "../library/model";
import { Jacket } from "../library/Volume";
import { ReviewDecorationSvg } from "./ReviewDecorationSvg";
import type {
  IllustratedReviewDesign,
  IllustratedReviewDocument,
  ReviewDecoration,
  ReviewSectionId,
} from "./types";

type Props = {
  book: Book;
  token: string;
  doc: IllustratedReviewDocument;
  design: IllustratedReviewDesign;
  width?: number;
  editable?: boolean;
  selectedDecorationId?: string;
  onSelectDecoration?: (id: string) => void;
  onMoveDecoration?: (id: string, x: number, y: number) => void;
  onTapSection?: (sectionId: ReviewSectionId) => void;
  hidePrivateDates?: boolean;
};

function DraggableDecoration({
  dec,
  pageW,
  pageH,
  editable,
  selected,
  accent,
  onSelect,
  onMove,
}: {
  dec: ReviewDecoration;
  pageW: number;
  pageH: number;
  editable?: boolean;
  selected?: boolean;
  accent: string;
  onSelect?: () => void;
  onMove?: (x: number, y: number) => void;
}) {
  const startRef = useRef({ x: dec.x, y: dec.y });
  const [livePos, setLivePos] = useState<{ x: number; y: number } | null>(null);
  const pos = livePos || { x: dec.x, y: dec.y };

  const pan = useRef(
    PanResponder.create({
      onStartShouldSetPanResponder: () => !!editable,
      onPanResponderGrant: () => {
        startRef.current = { x: dec.x, y: dec.y };
        onSelect?.();
      },
      onPanResponderMove: (_, g) => {
        if (!editable) return;
        let nx = Math.max(4, Math.min(96, startRef.current.x + (g.dx / pageW) * 100));
        let ny = Math.max(4, Math.min(96, startRef.current.y + (g.dy / pageH) * 100));
        // Gentle alignment snapping to 5% grid
        if (Math.abs(nx - 50) < 2) nx = 50;
        if (Math.abs(ny - 50) < 2) ny = 50;
        setLivePos({ x: Number(nx.toFixed(1)), y: Number(ny.toFixed(1)) });
      },
      onPanResponderRelease: (_, g) => {
        if (!editable) return;
        const nx = Math.max(4, Math.min(96, Number((startRef.current.x + (g.dx / pageW) * 100).toFixed(1))));
        const ny = Math.max(4, Math.min(96, Number((startRef.current.y + (g.dy / pageH) * 100).toFixed(1))));
        setLivePos(null);
        onMove?.(nx, ny);
      },
    }),
  ).current;

  const baseSize = Math.round(44 * (pageW / 680) * dec.scale);

  return (
    <View
      {...(editable ? pan.panHandlers : {})}
      pointerEvents={editable ? "auto" : "none"}
      style={{
        position: "absolute",
        left: `${pos.x}%`,
        top: `${pos.y}%`,
        transform: [
          { translateX: -baseSize / 2 },
          { translateY: -baseSize / 2 },
          { rotate: `${dec.rotation}deg` },
        ],
        opacity: dec.opacity,
        borderWidth: selected ? 1.5 : 0,
        borderStyle: "dashed",
        borderColor: accent,
        borderRadius: 6,
        padding: selected ? 2 : 0,
        zIndex: 12,
      }}
    >
      <ReviewDecorationSvg motif={dec.motif} color={dec.color} size={baseSize} />
    </View>
  );
}

export function ReviewPageRenderer({
  book,
  token,
  doc,
  design,
  width = 680,
  editable = false,
  selectedDecorationId,
  onSelectDecoration,
  onMoveDecoration,
  onTapSection,
  hidePrivateDates = false,
}: Props) {
  const scale = width / 680;
  const pageHeight = Math.round(width * 1.41);
  const pal = design.palette;
  const typo = design.typography;

  const visibleSections = doc.sectionOrder.filter(
    (id) => doc.sections[id]?.visible && (doc.sections[id]?.body?.trim() || editable),
  );
  const leftColIds = visibleSections.filter((_, i) => i % 2 === 0);
  const rightColIds = visibleSections.filter((_, i) => i % 2 === 1);

  const renderStars = (stars: number | null) => {
    if (stars == null) return null;
    const full = Math.floor(stars);
    const half = stars - full >= 0.5;
    return (
      <View style={{ flexDirection: "row", alignItems: "center", gap: 3 * scale }}>
        {[1, 2, 3, 4, 5].map((n) => (
          <Text
            key={n}
            style={{
              fontSize: 18 * scale,
              color: n <= full ? pal.accent : n === full + 1 && half ? pal.secondary : `${pal.meta}55`,
            }}
          >
            {n <= full ? "★" : n === full + 1 && half ? "⯨" : "☆"}
          </Text>
        ))}
        <Text style={{ fontFamily: "Mono", fontSize: 12 * scale, color: pal.meta, marginLeft: 4 * scale }}>
          {stars.toFixed(1)}
        </Text>
      </View>
    );
  };

  const renderSectionBlock = (id: ReviewSectionId) => {
    const sec = doc.sections[id];
    if (!sec) return null;
    return (
      <Pressable
        key={id}
        disabled={!editable || !onTapSection}
        onPress={() => onTapSection?.(id)}
        style={{
          gap: 5 * scale,
          padding: 10 * scale,
          borderRadius: 8 * scale,
          backgroundColor: `${pal.paper}CC`,
          borderWidth: 1,
          borderColor: `${pal.accent}2A`,
        }}
      >
        <View
          style={{
            alignSelf: "flex-start",
            backgroundColor: `${pal.brushStroke}66`,
            paddingHorizontal: 8 * scale,
            paddingVertical: 3 * scale,
            borderRadius: 4 * scale,
          }}
        >
          <Text
            style={{
              fontFamily: typo.headingFont,
              fontSize: 15 * typo.headingScale * scale,
              color: pal.ink,
              fontWeight: "600",
            }}
          >
            {sec.heading}
          </Text>
        </View>
        <Text
          style={{
            fontFamily: typo.bodyFont,
            fontSize: Math.max(9.5, typo.bodySize * scale),
            lineHeight: Math.max(13, typo.bodySize * 1.45 * scale),
            color: pal.body,
          }}
        >
          {sec.body || "(Tap to add content)"}
        </Text>
      </Pressable>
    );
  };

  const aboutItems = [
    doc.genre ? ["Genre", doc.genre] : null,
    doc.setting ? ["Setting", doc.setting] : null,
    doc.pageCount ? ["Length", doc.pageCount] : null,
    doc.publicationDate ? ["Published", doc.publicationDate] : null,
    !hidePrivateDates && doc.startedAt ? ["Started", doc.startedAt] : null,
    !hidePrivateDates && doc.completedAt ? ["Finished", doc.completedAt] : null,
    !hidePrivateDates && doc.readingDuration ? ["Read Time", doc.readingDuration] : null,
  ].filter(Boolean) as [string, string][];

  const coverW = Math.round(132 * design.coverScale * scale);

  return (
    <View
      accessible
      accessibilityLabel={`Illustrated review page for ${doc.bookTitle} by ${doc.authorName}`}
      style={{
        width,
        minHeight: pageHeight,
        backgroundColor: pal.bg,
        borderRadius: 10 * scale,
        borderWidth: 1.5,
        borderColor: `${pal.meta}44`,
        padding: 26 * scale,
        gap: 14 * scale,
        position: "relative",
        overflow: "hidden",
      }}
    >
      {/* Subtle Paper Texture Lines (Notebook Ruled / Aged Parchment) */}
      {design.paperTexture === "notebook_ruled" && (
        <View pointerEvents="none" style={{ position: "absolute", inset: 0 }}>
          {Array.from({ length: 28 }, (_, i) => (
            <View
              key={i}
              style={{
                position: "absolute",
                top: (36 + i * 32) * scale,
                left: 0,
                right: 0,
                height: 1,
                backgroundColor: `${pal.accent}18`,
              }}
            />
          ))}
          <View
            style={{
              position: "absolute",
              top: 0,
              bottom: 0,
              left: 38 * scale,
              width: 1.5,
              backgroundColor: `${pal.secondary}35`,
            }}
          />
        </View>
      )}

      {/* Decorative Illustrations Layer */}
      {design.decorations.map((dec) => (
        <DraggableDecoration
          key={dec.id}
          dec={dec}
          pageW={width}
          pageH={pageHeight}
          editable={editable}
          selected={selectedDecorationId === dec.id}
          accent={pal.accent}
          onSelect={() => onSelectDecoration?.(dec.id)}
          onMove={(x, y) => onMoveDecoration?.(dec.id, x, y)}
        />
      ))}

      {/* Header Banner */}
      <View style={{ alignItems: "center", gap: 4 * scale, zIndex: 5 }}>
        <View
          style={{
            backgroundColor: `${pal.brushStroke}88`,
            paddingHorizontal: 20 * scale,
            paddingVertical: 6 * scale,
            borderRadius: 12 * scale,
            transform: [{ rotate: "-1deg" }],
          }}
        >
          <Text
            style={{
              fontFamily: typo.headingFont,
              fontSize: 30 * typo.headingScale * scale,
              color: pal.ink,
              letterSpacing: 1.5 * scale,
              textAlign: "center",
            }}
          >
            {doc.titleHeading || "BOOK REVIEW"}
          </Text>
        </View>
        <Text
          style={{
            fontFamily: "Italic",
            fontSize: 17 * scale,
            color: pal.accent,
            textAlign: "center",
          }}
        >
          {doc.bookTitle} — {doc.authorName}
        </Text>
        {design.ratingPlacement === "header" && renderStars(doc.ratingStars)}
      </View>

      {/* Top Editorial Hero Row: 2.5D Cover + Metadata + Featured Quote */}
      <View style={{ flexDirection: "row", gap: 16 * scale, alignItems: "flex-start", zIndex: 5 }}>
        {/* Left Hero: 2.5D/3D Physical Book Presentation + Rating */}
        <View style={{ alignItems: "center", gap: 8 * scale, width: coverW + 24 * scale }}>
          <View
            style={{
              padding: 4 * scale,
              backgroundColor: pal.paper,
              borderRadius: 6 * scale,
              borderRightWidth: 5 * scale,
              borderBottomWidth: 5 * scale,
              borderColor: "#E8DAC0",
              shadowColor: "#18120F",
              shadowOpacity: 0.28,
              shadowRadius: 10 * scale,
              elevation: 6,
              transform:
                design.coverPresentation === "3d_angled"
                  ? [{ perspective: 600 }, { rotateY: "-10deg" }, { rotateZ: "-2deg" }]
                  : design.coverPresentation === "ribbon_pinned"
                    ? [{ rotateZ: "1.5deg" }]
                    : [],
            }}
          >
            <Jacket book={book} token={token} width={coverW} />
          </View>
          {design.ratingPlacement === "below_cover" && renderStars(doc.ratingStars)}
          {!!doc.recommendationVerdict && (
            <View
              style={{
                backgroundColor: pal.accent,
                paddingHorizontal: 9 * scale,
                paddingVertical: 4 * scale,
                borderRadius: 12 * scale,
              }}
            >
              <Text style={{ color: "#FFFFFF", fontFamily: "Mono", fontSize: 10 * scale, textAlign: "center" }}>
                {doc.recommendationVerdict}
              </Text>
            </View>
          )}
        </View>

        {/* Right Hero: About the Book + Star Rating + Featured Quote */}
        <View style={{ flex: 1, gap: 10 * scale }}>
          {design.ratingPlacement === "beside_cover" && renderStars(doc.ratingStars)}

          {aboutItems.length > 0 && (
            <View
              style={{
                backgroundColor: `${pal.paper}DD`,
                borderRadius: 8 * scale,
                borderWidth: 1,
                borderColor: `${pal.accent}35`,
                padding: 10 * scale,
                gap: 4 * scale,
              }}
            >
              <Text style={{ fontFamily: typo.headingFont, fontSize: 14 * scale, color: pal.accent, fontWeight: "600" }}>
                About the Book
              </Text>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 8 * scale }}>
                {aboutItems.map(([k, v]) => (
                  <Text key={k} style={{ fontFamily: "Body", fontSize: 11 * scale, color: pal.body }}>
                    <Text style={{ fontWeight: "700", color: pal.ink }}>{k}: </Text>
                    {v}
                  </Text>
                ))}
              </View>
            </View>
          )}

          {doc.featuredQuote && (
            <View
              style={{
                backgroundColor: pal.quoteBg,
                borderLeftWidth: 3.5 * scale,
                borderLeftColor: pal.secondary,
                borderRadius: 6 * scale,
                padding: 11 * scale,
                gap: 4 * scale,
              }}
            >
              <Text
                style={{
                  fontFamily: typo.quoteFont,
                  fontSize: Math.max(10.5, 13.5 * scale),
                  lineHeight: Math.max(14, 19 * scale),
                  color: pal.ink,
                }}
              >
                “{doc.featuredQuote.text}”
              </Text>
              <Text style={{ fontFamily: "Mono", fontSize: 10 * scale, color: pal.meta }}>
                — {doc.featuredQuote.sourceLocation}
              </Text>
            </View>
          )}
        </View>
      </View>

      {!!doc.insufficientDataNotice && (
        <View
          style={{
            backgroundColor: `${pal.paper}E8`,
            borderWidth: 1,
            borderColor: pal.secondary,
            borderRadius: 7 * scale,
            padding: 8 * scale,
            zIndex: 5,
          }}
        >
          <Text style={{ fontFamily: "Body", fontSize: 11 * scale, color: pal.meta }}>
            {doc.insufficientDataNotice}
          </Text>
        </View>
      )}

      {/* Two-Column Editorial Scrapbook Body */}
      {design.template === "minimal_archival" ? (
        <View style={{ gap: 10 * scale, zIndex: 5 }}>
          {visibleSections.map(renderSectionBlock)}
        </View>
      ) : (
        <View style={{ flexDirection: "row", gap: 12 * scale, zIndex: 5, alignItems: "flex-start" }}>
          <View style={{ flex: 1, gap: 10 * scale }}>
            {leftColIds.map(renderSectionBlock)}
          </View>
          <View style={{ flex: 1, gap: 10 * scale }}>
            {rightColIds.map(renderSectionBlock)}
          </View>
        </View>
      )}

      {/* Subtle Footer Mark */}
      <View style={{ marginTop: "auto", paddingTop: 6 * scale, flexDirection: "row", justifyContent: "space-between", zIndex: 5 }}>
        <Text style={{ fontFamily: "Mono", fontSize: 9 * scale, color: pal.meta }}>
          BOOKLYNN READING ARCHIVE · {design.themeName.toUpperCase()}
        </Text>
        <Text style={{ fontFamily: "Mono", fontSize: 9 * scale, color: pal.meta }}>
          ✦
        </Text>
      </View>
    </View>
  );
}
