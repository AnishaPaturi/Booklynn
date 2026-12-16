# Booklynn — Google AI Studio Experimental Literary Sanctuary (`booklynn-studio`)

An independent, isolated full-stack TypeScript, React 19, Three.js, PWA, and Node/TypeScript AI & Sync Gateway implementation of **Booklynn** containing all **8 development phases**, **71 primary screens**, **20 integrated AI modules**, genuine **3D bookshelves & figurines**, **intelligent folder scanning**, **real-time streaming speech-to-text dictation**, **ebook & audiobook playback**, **unified journal**, and **AI-illustrated scrapbook reviews**.

> **Isolation & Provenance Guarantee**: This implementation lives entirely inside `booklynn-studio/` so it does **not** overwrite existing git branches (such as `feat/booklynn-phase-d`), existing Flutter/Expo directories, or production Railway and Neon PostgreSQL infrastructure. Sample records are explicitly tagged `Sample Record` (`recordOrigin: "sample"`).

## Quick Start (Isolated Local Development)

1. Install dependencies:
   ```powershell
   cd booklynn-studio
   npm install
   ```
2. Optional server-side Gemini configuration (never exposed to browser JS):
   ```powershell
   $env:GEMINI_API_KEY="your-key-here"   # optional; local deterministic modules work without it
   ```
3. Start the server-side AI & Sync Gateway (port `51490`) and Vite PWA (port `51491`):
   ```powershell
   npm run server
   # In a second terminal:
   npm run dev
   ```
4. Build production PWA & run automated verification:
   ```powershell
   npm run check
   npm run build
   npm test
   npm run test:browser
   ```

## Documentation
- [Architecture, 17-Domain Data Model, Sync, AI Modules, Expo Migration & 71-Screen Completion Report](docs/ARCHITECTURE_AND_COMPLETION.md)
