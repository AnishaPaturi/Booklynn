# Phase B local verification

Branch feat/booklynn-phase-b builds on 092951f. See PHASE_A.md for local Postgres and API startup. Run npm.cmd ci, npm.cmd run pwa and npm.cmd run serve from frontend/booklynn. Use http://localhost:51481 with API port 51482. Use disposable local accounts.

|Screen|Delivered and remaining|
|---|---|
|B1|Warm light and dark Home, goals, streak, repositionable activity panel, 3D sanctuary with 19 selectable books. Limited decoration interaction.|
|B2|Virtualized covers, lists and spines, filters, sorting, sequential batch actions. Full snapshot still loads into memory.|
|B3|Local scopes and cancellable online catalogue search.|
|B4–5|Onboarding suggestions, genre discovery, hide feedback and edition confirmation. No live trends or automatic series discovery.|
|B6|Persistent favourites.|
|B7|Interactive 3D book, web cover textures, personal cropped jacket sides, simpler native rendering, reading cycles, half-star reviews, DNF, progress, extracted text and basic web audio checkpoints. Full readers belong to D and E.|
|B8|Manual, catalogue, EAN camera, CSV preview, file inspection and upload. JPEG/PNG crop follows prior local artwork concept. No perspective correction, verified automatic spine lookup or XLSX. Camera and multi-audio need device tests.|
|B9|Metadata edits and discard protection. Drafts in memory.|
|B10|Confirm trash, undo and restore using existing retention. Permanent deletion and file removal need further testing.|

Spring library snapshot, mutations, cycles, layout, feedback, inspection and jacket routes use authenticated ownership. V36–39 applied to local PostgreSQL only. Revisions and retries protect new writes. Legacy writers and offline reconciliation remain gaps. Active pages poll periodically. Normalized jacket art is deduplicated per user and costs up to 1 MiB per unique image. No Railway or Neon deployment or new paid resources.

Local checks passed for TypeScript, ESLint, 11 unit cases including filtering 10k records, npm run integration, npm run library with two sessions and another owner, npm run browser, npm run library-browser including CSV, catalogue and jacket, and node tests/install.mjs. Full Maven suite, native device QA and permanent removal unverified. Audit reported 19 moderate and 6 high dependency findings. No forced upgrades.

Android ARM64 debug build with embedded JS succeeded with JDK 17 using PHASE_A.md instructions. Use adb reverse tcp:51482 tcp:51482. iOS Expo export succeeded via npx expo export --platform ios --output-dir dist-native/ios --max-workers 1. Signing and installation require separate testing. PWA exported and Chrome installability checked.
