# Browser reader and platform setup

## Chrome and Microsoft Edge

Open `chrome://extensions` or `edge://extensions`, enable Developer mode, and choose **Load unpacked**. Select this project's `browser_extension` folder. Open a normal webpage and click the extension. It reads selected text when you highlight some text, or the main page content otherwise.

**Read aloud** uses the browser speech engine. **Download text** saves a TXT file for **Audiobooks → Import → Import text for read-aloud → Import TXT or XLSX**. The **Open Reading Sanctuary** link points to the local web app on port 51584. Protected browser pages and built-in PDF viewers may block access.

**Ask local AI** sends the current excerpt and question to Ollama on this computer after you allow local access. Start Ollama with `qwen2.5:1.5b` available. If Ollama rejects the extension origin, add the exact extension origin (shown as its ID on the extensions page, prefixed with `chrome-extension://`) to Ollama's `OLLAMA_ORIGINS` before restarting Ollama.

## Library and reading position

Sign in to the same account on clients that point to the same backend. For a shared deployment, set `--dart-define=API_BASE_URL=https://your-backend.example` when building the Flutter app. The authenticated library and supported reader positions use the backend. Device-local sources and guest data stay on the device.

## Drive, Dropbox, and Canvas

Choose a supported downloaded file in the app's import picker. On devices where Google Drive or Dropbox appears as a file provider, choose the file there. For Canvas course material, download files through Canvas or capture readable LMS page text with the browser extension while signed in. Direct account integration and automatic source synchronization with these providers require separate connectors.

## Native builds

Android, iOS, Windows, and macOS have Flutter runner projects. iOS and macOS builds require Xcode on a Mac. Windows builds require the Visual Studio Desktop development with C++ workload. Browser extensions are supplied as unpacked source.

