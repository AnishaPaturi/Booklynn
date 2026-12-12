# Phase H additional screens

The two retired screens were Offline Downloads and Podcast Studio. The obsolete downloads link now opens Storage & Sync. Existing reader and playback file access, shared caches, import scanning, account records, and saved or exported recordings keep their existing paths. No user data migration is part of the removal.

| Screen | Implementation |
| --- | --- |
| Edit Bookshelf | Existing native editor and save path retained |
| Book Import | Direct native route using the existing upload and review flow |
| Audiobook Import | Existing native importer wired to its route. The iOS cloud Library configuration uses the cloud upload flow. |
| Alternative Audiobook Library | Collection alias reuses the Phase 5 3D library and the same account data |
| Book Annotations Panel | Existing reader panel and annotation services retained |
| Storage Management | Existing Storage & Sync page with a legacy Downloads redirect |
| Offline Downloads | Screen and screen-specific tests retired |
| Document Workspace | Existing native editor, imports, and export formats retained |
| Meeting Notes | Existing native recorder and note workflow retained |
| Podcast Studio | Removed its screen and entry buttons from narration and Reading Assistant |
| Reading Assistant | Existing native prompt, summary, quiz, and document context controls retained |
| Voice Writing | Shared Three.js studio with access to the native dictation editor |
| Voiceover Studio | Shared Three.js studio with access to the native script, voice, and export tools |

Device dictation, voiceover export, iOS cloud import and reopen, and same-account sync still require end-to-end testing. The changes introduce no database migration or production deployment.
