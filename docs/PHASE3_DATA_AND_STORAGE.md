# Booklynn Phase 3 — 3D Bookshelves, Collections & Cinematic Interactions

Branch: `feat/phase3-3d-bookshelves-collections` (branched off Phase 1 `feat/phase1-3d-entry-auth` @ `19f3e2a`)

## 1. Screen Classification & Shared Rendering Reuse

Phase 3 implements Screens 16–24 exclusively on top of Phase 1's shared Three.js r159 + `flutter_inappwebview` engine (`lib/core/rendering3d/`, `assets/3d/sanctuary_engine.js`), extended by `assets/3d/bookshelf_scenes.js` (`27,088` bytes) and `lib/core/bookshelf3d/`. Zero competing 3D engines or static cover-card substitutes are used.

| # | Screen | Route | Rendering Mode | Controller / Implementation |
|---|--------|-------|----------------|-----------------------------|
| 16 | All Bookshelves | `/bookshelves` | Genuine Full 3D | `BookshelvesGallery3DView` (`BookshelfGallerySceneController`) |
| 17 | Individual Bookshelf | `/bookshelf/:id` | Genuine Full 3D | `BookshelfDetailScreen` (`BookshelfDetailSceneController`) |
| 18 | Currently Reading | `/tracker/reading` | Genuine Full 3D | `ReadingTrackerScreen` (`ReadingDeskSceneController`) |
| 19 | Want to Read / TBR | `/tracker/tbr` | Genuine Full 3D | `ReadingTrackerScreen` (`BookshelfDetailSceneController`) |
| 20 | Completed Books | `/tracker/completed` | Genuine Full 3D | `ReadingTrackerScreen` (`BookshelfDetailSceneController`) |
| 21 | Did Not Finish | `/tracker/dnf` | Genuine Full 3D | `ReadingTrackerScreen` (`BookshelfDetailSceneController`) |
| 22 | DNF Cinematic Experience | `/dnf/:id` | Full Cinematic 3D | `DnfCinematicScreen` (`DnfCinematicSceneController`) |
| 23 | Saved Highlights | `/highlights` | Native Flutter UI | `SavedHighlightsScreen` (no 3D engine loop) |
| 24 | Favorite Quotes | `/quotes` | Native Flutter UI | `FavoriteQuotesScreen` (no 3D engine loop) |

> **Compatibility Preservations**
> - `BookshelvesScreen(activeRoute: '/library')` keeps the existing `/library` shelving layout intact while `/bookshelves` routes into `BookshelvesGallery3DView`.
> - `EditBookshelfScreen` (Screen 53) remains native Flutter and integrates directly with gallery & detail screens.
> - `SavedHighlightsScreen` and `FavoriteQuotesScreen` run zero `SanctuaryViewport` / WebGL loops and keep highlight vs. quote lifecycles strictly independent.

---

## 2. Shared Virtual Shelf & Book Architecture (`lib/core/bookshelf3d/`)

- **`VirtualBookSpec` (`virtual_book_spec.dart`)**: Non-duplicating 3D projection of an authoritative `Book` record. Derives realistic physical dimensions (`heightM` 0.185–0.275m, `widthM` 0.14–0.175m, `thicknessM` 0.022–0.058m from page count), spine/cover/foil palettes, remote cover artwork URL (`effectiveCoverUrl`), and proportional bookmark depth (`bookmarkFraction`) without copying files or mutating reading records.
- **`ShelfArrangementConfig` (`shelf_customization.dart`)**: Compact JSON model for 6 shelf finishes (`naturalOak`, `darkWalnut`, `whitePainted`, `matteBlack`, `warmCream`, `sageGreen`), 5 structures (`traditional`, `floating`, `modular`, `cabinet`, `minimalist`), 4 lighting presets (`naturalDaylight`, `warmReadingLamp`, `eveningAmbience`, `softStudio`), sort criteria (8 options), arrangement modes (`automatic`, `manual`, `spineFacing`, `frontCoverFacing`, `horizontalStacks`), and optional `manualPlacements`.
- **`ShelfLayoutEngine` (`shelf_layout_engine.dart`)**: Deterministic, collision-verified placement engine (`ShelfLayoutResult.hasCollisions()`) supporting upright spines, cover-facing stands, bounded horizontal stacks, leaning end-books, and automatic multi-bay overflow expansion with zero dropped books.
- **`Book3DInspectionOverlay` & `ShelfCustomizeSheet`**: Shared native Flutter HUDs providing accessible X/Y/Z axis rotation controls (`Turn Spine`, `Turn Cover`, `Tilt X`, `Roll Z`), status transitions, reading/listening launch, shelf removal (preserving the underlying library book), and manual-order overwrite confirmation.

---

## 3. Database Compatibility & Neon Storage Impact

### Additive Flyway Migration (`V34__bookshelf_arrangement_config.sql`)
```sql
ALTER TABLE bookshelves
ADD COLUMN IF NOT EXISTS arrangement_config TEXT;
```
- **Zero enum risk**: Does **not** alter or recreate the existing PostgreSQL `reading_status` enum (`TO_READ`, `CURRENTLY_READING`, `COMPLETED`, `DNF`, `DELETED`).
- **Rollback strategy**: `ALTER TABLE bookshelves DROP COLUMN IF EXISTS arrangement_config;`
- **Backend sync**: `Bookshelf`, `CreateBookshelfRequest`, `UpdateBookshelfRequest`, `BookshelfResponse`, and `BookshelfService` pass nullable `arrangementConfig` JSON through Railway to Neon so shelf layouts created on Android reconstruct identically on iOS.

### Neon & App Bundle Storage Calculations
- **Automatic bookshelf config (`ShelfArrangementConfig().estimatedStorageBytes`)**: `~110–130 bytes` per `bookshelves` row (material, structure, lighting, mode, sort, schema version). For 10 custom shelves: `< 1.3 KB` total.
- **Manual placement override (`BookPlacementSpec`)**: Compact short-key JSON `{"b":"<uuid>","c":0,"o":1,"r":"upright"}` (`~55–68 bytes` per manually placed book). A 100-book manually arranged shelf requires `~6.0 KB` in `arrangement_config`.
- **Book files / highlights / quotes**: Zero extra EPUB/PDF/audio downloads for TBR or shelf previews; highlights (`annotations.type = 'HIGHLIGHT'`) and quotes (`annotations.type = 'QUOTE'`) reuse the existing `annotations` table without duplication.
- **Bundled 3D assets**: Procedural shelf geometry and shared CanvasTextures are generated at runtime using `assets/3d/bookshelf_scenes.js` (`27,088` bytes) alongside existing `three.min.js` (`668,024` bytes) and `sanctuary_engine.js` (`37,097` bytes) — **zero new third-party dependencies added** to `pubspec.yaml`.

---

## 4. Rendering Performance & Resource Lifecycle

- **Scene Windowing & Bay Pagination**: `BookshelfDetailScreen` and `ReadingTrackerScreen` paginate large collections into discrete 3D shelving bays (`Bay X/Y`), keeping active GPU mesh counts bounded regardless of library size.
- **Procedural Geometry & Texture Efficiency**: Shelving frames share reusable oak/walnut/matte/cream/sage PBR materials; book volumes share indexed 6-material box geometry and cached `256x1024` spine/cover `CanvasTexture`s with optional async `TextureLoader` overlays for cover art.
- **Lifecycle Suspension & Native Fallback**: Managed exclusively through `SanctuaryViewport`, automatically pausing animation frames when backgrounded/hidden, releasing WebGL geometries/materials/textures on disposal, respecting `MediaQuery.disableAnimations` reduced motion, and falling back seamlessly to `BookCoverGrid` / `BurningBookEffect` native UIs if WebGL is unavailable.

---

## 5. Verification Status

- **Completed in automated environment**:
  - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
  - `flutter test --no-pub`: **551/551 passed** (covering existing Phase 1/reader/library/DNF/TTS suites + new `test/core/bookshelf3d_layout_and_customization_test.dart` & `test/features/bookshelf/phase3_bookshelf_3d_screens_test.dart`)
  - Backend Maven `./mvnw.cmd test`: **208/208 passed**
  - Android release APK (`flutter build apk --release`): verified cleanly on this Windows host.
- **Pending manual / macOS checks**:
  - Physical iOS / Android touch gesture responsiveness & 60 FPS GPU profiling on real devices.
  - macOS Xcode `.ipa` archive & AltStore sideloading (or GitHub Actions `ios-build.yml` workflow dispatch).
  - Live Railway + Neon staging DB execution of `V34__bookshelf_arrangement_config.sql` during backend deploy.
