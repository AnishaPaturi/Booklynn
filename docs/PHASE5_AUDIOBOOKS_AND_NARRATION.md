# Phase 5 audiobook and narration integration

Phase 5 is based on Phase 2 commit `68b66dc` and reuses Phase 1's Three.js viewport and Phase 2's virtual book model. The Phase 3 branch is separate. No Phase 4 branch was visible in the remote branch inventory during the audit. Chapter, track and narrator behavior still use the repository's existing audio interfaces.

| Screen | Existing source and data | Phase 5 behavior and remaining checks |
| --- | --- | --- |
| Audiobook Library | `audiobook_library_page.dart`, filtered standalone and attached audiobook providers | Mobile listening gallery displays the same filtered titles. Browse and import retains original search, sort, filters, file pickers, batch import, and resume controls. Selecting attached audio opens its existing listening route. |
| Audiobook Details | `audiobook_details_page.dart`, local audiobook, track, chapter, and bookmark repository | Existing native screen and actions retained. Physical-device chapter and source-availability checks remain. |
| Audiobook Player | `audiobook_player_page.dart`, standalone playback service and background handler | Shared 3D scene renders above native playback controls. Lighting responds to playing and buffering state. Existing chapter, speed and sleep behavior stay with the player service. |
| Listening Player | `audiobook_screen.dart`, attached-book audio notifier and current track | The same scene accepts attached-audio metadata. Existing narration-mode navigation, stream URLs, media controls and progress remain with the original route. |
| Audiobook Bookmarks | `audiobook_bookmarks_page.dart`, existing bookmark service | Native filters and bookmark jumps retained. Cloud reconciliation remains pending. |
| Listening History | `audiobook_history_page.dart`, history service and actual listening duration | Native history and playback links retained. Cross-device session aggregation remains pending. |
| Audiobook Settings | `audiobook_settings_page.dart`, local settings and the playback service | Native controls retained. Shared account settings and studio presets remain pending. |
| Narration Sources | `narration_sources_screen.dart`, existing document sources and extraction services | Existing import and preparation flows remain native. Phase 4 locator and extraction agreement remains pending. |
| Narration Player | `tts_screen.dart`, TTS notifier, segment and speech engine state | Native text and current narration controls retained. Device-specific word highlighting, interruptions, and background narration still need verification. |
| Voice Recorder | `voice_recorder_screen.dart`, platform microphone bridge and account-scoped device preferences | Live duration excludes paused time, saved recordings display duration, and the back action prompts to save an active recording. Existing recordings without duration still load. |

## Rendering and storage

A single viewport hosts the listening gallery and both playback scenes. The viewport reads playback state. It never invokes playback or creates its own audio engine. Rendering falls back to native artwork if WebGL fails or accessible navigation is enabled. The lighting pulse is tied to active playback state. It does not represent measured audio frequencies.

This change introduces no database migration, new storage provider, playback dependency, or production deployment. Existing audiobook attachment storage, local audiobook metadata, bookmark persistence, narration data, recorder files, and widget bridges remain in use. Device-local records must be reviewed against the earlier Neon-only requirement before migration. Existing audio should remain available until imports, reopen, media controls and playback position are verified on a clean mobile device.

Remaining delivery work includes real-device background and lock-screen testing, consolidated audio-focus ownership across the two audiobook paths and narration/recording, Phase 4 locator integration, verified cross-device writes through Railway and Neon, and widget/device performance checks.
