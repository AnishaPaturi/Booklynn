package com.example.reading_sanctuary_app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.view.KeyEvent
import android.view.WindowManager
import androidx.annotation.NonNull
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {

    companion object {
        private const val CHANNEL_NAME = "reading_sanctuary/saf"
        private const val REQUEST_CODE_OPEN_DOCUMENT_TREE = 4242
    }

    private val pendingFileOpens = ArrayDeque<Intent>()
    private var launcherWidgetChannel: MethodChannel? = null
    private var voiceRecorder: VoiceRecorder? = null
    private val voiceover by lazy { VoiceoverSpeech(this) }
    private var pendingDictation: MethodChannel.Result? = null
    private var pendingOcr: MethodChannel.Result? = null
    private var captureSpine = false
    private var captureFile: java.io.File? = null

    private var pendingFolderPickerResult: MethodChannel.Result? = null
    private val backgroundExecutor = Executors.newFixedThreadPool(2)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeStreamSessions = ConcurrentHashMap<String, InputStream>()
    private var readerPlatformChannel: MethodChannel? = null
    private var volumeFlipEnabled: Boolean = false
    private var pendingNotificationRoute: String? = null
    private var pendingNotificationOwner: String? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingNotificationOwner = intent?.getStringExtra("booklynnNotificationOwner")
        pendingNotificationRoute = intent?.getStringExtra(BooklynnNotifications.extraRoute)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booklynn/notifications")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "state" -> result.success(BooklynnNotifications.settings(this))
                        "setOwner" -> {
                            BooklynnNotifications.setOwner(
                                this, call.argument<String>("owner") ?: "guest"
                            )
                            result.success(null)
                        }
                        "setSession" -> {
                            BooklynnNotifications.setSession(
                                this,
                                call.argument<String>("owner") ?: "guest",
                                requireNotNull(call.argument<String>("baseUrl")),
                                requireNotNull(call.argument<String>("token"))
                            )
                            result.success(null)
                        }
                        "clearSession" -> {
                            BooklynnNotifications.clearSession(this)
                            result.success(null)
                        }
                        "configure" -> {
                            BooklynnNotifications.configure(
                                this, requireNotNull(call.argument<String>("category")),
                                requireNotNull(call.argument<Boolean>("enabled")),
                                requireNotNull(call.argument<Int>("hour")),
                                requireNotNull(call.argument<Int>("minute"))
                            )
                            result.success(null)
                        }
                        "configureAll" -> {
                            BooklynnNotifications.configureAll(
                                this,
                                call.argument<String>("owner") ?: "guest",
                                call.argument<List<String>>("enabled") ?: emptyList(),
                                requireNotNull(call.argument<Int>("hour")),
                                requireNotNull(call.argument<Int>("minute"))
                            )
                            result.success(null)
                        }
                        "publish" -> {
                            BooklynnNotifications.publish(
                                this,
                                requireNotNull(call.argument<String>("id")),
                                requireNotNull(call.argument<String>("category")),
                                requireNotNull(call.argument<String>("title")),
                                requireNotNull(call.argument<String>("body")),
                                call.argument<String>("actionRoute") ?: "/notifications",
                                call.argument<Boolean>("bypassPreference") ?: false,
                                call.argument<String>("owner") ?: "guest"
                            )
                            result.success(null)
                        }
                        "markRead" -> {
                            BooklynnNotifications.markRead(this, call.argument<String>("id"))
                            result.success(null)
                        }
                        "takeRoute" -> {
                            val route = pendingNotificationRoute?.takeIf { pendingNotificationOwner == BooklynnNotifications.currentOwner(this) }
                            pendingNotificationRoute = null
                            result.success(route)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: IllegalArgumentException) {
                    result.error("INVALID_NOTIFICATION", error.message, null)
                }
            }

        LauncherAudioCommands.connect(this)
        val voiceRecorderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booklynn/voice_recorder")
        val recorder = VoiceRecorder(this, voiceRecorderChannel::invokeMethod)
        voiceRecorder = recorder
        voiceRecorderChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> recorder.start(result)
                "pause" -> recorder.setPaused(true, result)
                "resume" -> recorder.setPaused(false, result)
                "stop" -> recorder.stop(result)
                "shareTranscript" -> {
                    val text = call.argument<String>("text")
                    if (text.isNullOrBlank()) {
                        result.error("EMPTY_TRANSCRIPT", "There is no transcript to share.", null)
                    } else {
                        try {
                            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            startActivity(Intent.createChooser(shareIntent, "Share transcript"))
                            result.success(null)
                        } catch (_: android.content.ActivityNotFoundException) {
                            result.error("SHARE_UNAVAILABLE", "No app can share this transcript.", null)
                        }
                    }
                }
                "discard" -> {
                    recorder.close()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        launcherWidgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booklynn/launcher_widgets")
        launcherWidgetChannel?.setMethodCallHandler { call, result ->
            val prefs = BooklynnWidgetData.preferences(this)
            when (call.method) {
                "refreshAfterSignOut" -> {
                    val snapshotKeys = BooklynnWidgetData.snapshotKeys + listOf(
                        "widget_audio_status", "listening_catalog", "pdf_catalog",
                        "latest_transcript", "widget_hide_transcript_previews",
                        "widget_snapshot_theme", "widget_recordings",
                        "reading_longest_streak", "streak_last_active_date", "streak_total_active_days",
                        "now_playing_narrator", "now_playing_chapter_title",
                        "now_playing_chapter_number", "now_playing_chapter_count",
                        "now_playing_buffering", "now_playing_error",
                    )
                    // Clear every account-scoped widget store on sign-out.
                    val base = applicationContext
                    base.getSharedPreferences("booklynn_launcher_widgets_" +
                        (BooklynnWidgetData.accountId(this) ?: "signed-out"), Context.MODE_PRIVATE)
                        .edit().clear().commit()
                    val prefsDir = java.io.File(applicationInfo.dataDir, "shared_prefs")
                    prefsDir.listFiles()?.filter {
                        it.name.startsWith("booklynn_launcher_widgets_")
                    }?.forEach { file ->
                        val name = file.name.removeSuffix(".xml")
                        base.getSharedPreferences(name, Context.MODE_PRIVATE).edit().clear().commit()
                    }
                    prefs.edit().apply { snapshotKeys.forEach { remove(it) } }.apply()
                    java.io.File(filesDir, "widget_bookshelves").deleteRecursively()
                    LauncherAudioCommands.refreshViews(this)
                    BooklynnWidgetData.refresh(this, PdfReaderWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, TranscriptWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, ReadingStreakWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, TodayActivityWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, ReadingGoalsWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, ReadingCalendarWidgetProvider::class.java)
                    BooklynnWidgetData.refresh(this, PersonalBookshelfWidgetProvider::class.java)
                    result.success(null)
                }
                "takeExternalFile" -> {
                    // A cold-start intent stays available while the user signs in.
                    enqueueExternalFile(intent)
                    val next = pendingFileOpens.removeFirstOrNull()
                    if (next == null) {
                        result.success(null)
                    } else {
                        backgroundExecutor.execute {
                            try {
                                val file = describeExternalFile(next)
                                mainHandler.post { result.success(file) }
                            } catch (_: Exception) {
                                mainHandler.post {
                                    result.error("OPEN_FILE", "Booklynn could not read this attachment.", null)
                                }
                            }
                        }
                    }
                }
                "getReadingCheckIns" -> result.success(ReadingStreakWidgetProvider.dates(this).toList())
                "markReadingCheckIn" -> {
                    ReadingStreakWidgetProvider.checkIn(this)
                    result.success(ReadingStreakWidgetProvider.dates(this).toList())
                }
                "syncStreak" -> {
                    val dates = call.argument<List<String>>("dates").orEmpty()
                    val frozen = call.argument<List<String>>("frozenDates").orEmpty()
                    ReadingStreakWidgetProvider.syncDates(this, dates, frozen)
                    ReadingStreakWidgetProvider.syncExtras(
                        this,
                        streak = call.argument<Int>("streak"),
                        checkedInToday = call.argument<Boolean>("checkedInToday"),
                        longest = call.argument<Int>("longestStreak"),
                        lastActiveDate = call.argument<String>("lastActiveDate"),
                        totalActiveDays = call.argument<Int>("totalActiveDays"),
                    )
                    result.success(null)
                }
                "saveWidgetSnapshot" -> {
                    val kind = call.argument<String>("kind").orEmpty()
                    val json = call.argument<String>("json").orEmpty()
                    val allowed = setOf(
                        "now_playing", "shelf", "reader", "streak", "voice",
                        "today", "goals", "calendar", "bookshelf",
                    )
                    if (kind in allowed && json.isNotBlank()) {
                        val envelope = runCatching { org.json.JSONObject(json) }.getOrNull()
                        val owner = BooklynnWidgetData.accountId(this)
                        val snapshotOwner = envelope?.optString("accountId").orEmpty()
                        // Reject stale snapshots from a different account.
                        if (envelope != null &&
                            owner != null && owner == snapshotOwner &&
                            envelope.optString("kind") == kind && envelope.optInt("schemaVersion") == 2 &&
                            envelope.optJSONObject("data") != null &&
                            envelope.optLong("dataVersion") >= WidgetSnapshots.version(this, kind)) {
                            val theme = envelope.optString("theme", "light")
                            prefs.edit()
                                .putString("widget_snapshot_$kind", json)
                                .putString("widget_snapshot_theme", theme)
                                .apply()
                            when (kind) {
                                "now_playing", "shelf" -> LauncherAudioCommands.refreshViews(this)
                                "reader" -> {
                                    BooklynnWidgetData.refresh(this, PdfReaderWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, AudiobookShelfWidgetProvider::class.java)
                                }
                                "streak" -> {
                                    BooklynnWidgetData.refresh(this, ReadingStreakWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, ReadingCalendarWidgetProvider::class.java)
                                }
                                "voice" -> BooklynnWidgetData.refresh(this, TranscriptWidgetProvider::class.java)
                                "today" -> {
                                    BooklynnWidgetData.refresh(this, TodayActivityWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, ReadingCalendarWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, ReadingStreakWidgetProvider::class.java)
                                }
                                "goals" -> {
                                    BooklynnWidgetData.refresh(this, ReadingGoalsWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, TodayActivityWidgetProvider::class.java)
                                }
                                "calendar" -> {
                                    BooklynnWidgetData.refresh(this, ReadingCalendarWidgetProvider::class.java)
                                    BooklynnWidgetData.refresh(this, ReadingStreakWidgetProvider::class.java)
                                }
                                "bookshelf" -> BooklynnWidgetData.refresh(this, PersonalBookshelfWidgetProvider::class.java)
                            }
                        }
                    }
                    result.success(null)
                }
                "saveBookshelfImage" -> {
                    val fileName = call.argument<String>("fileName").orEmpty()
                    val base64 = call.argument<String>("base64").orEmpty()
                    val bytes = runCatching {
                        android.util.Base64.decode(base64, android.util.Base64.DEFAULT)
                    }.getOrNull()
                    if (fileName.isBlank() || bytes == null || bytes.isEmpty()) {
                        result.success("")
                    } else {
                        val safeName = fileName.map { ch ->
                            if (ch.isLetterOrDigit() || ch == '-' || ch == '_') ch else '_'
                        }.joinToString("").take(80)
                        val dir = java.io.File(filesDir, "widget_bookshelves")
                        dir.mkdirs()
                        val target = java.io.File(dir, "$safeName.png")
                        val ok = runCatching {
                            target.outputStream().use { it.write(bytes) }
                            true
                        }.getOrDefault(false)
                        result.success(if (ok) target.absolutePath else "")
                    }
                }
                "syncTodayActivity" -> {
                    prefs.edit()
                        .putInt("today_pages_read", call.argument<Int>("pagesRead") ?: 0)
                        .putInt("today_chapters_listened", call.argument<Int>("chaptersListened") ?: 0)
                        .putInt("today_reading_minutes", call.argument<Int>("readingMinutes") ?: 0)
                        .putInt("today_listening_minutes", call.argument<Int>("listeningMinutes") ?: 0)
                        .apply()
                    BooklynnWidgetData.refresh(this, TodayActivityWidgetProvider::class.java)
                    result.success(null)
                }
                "syncGoals" -> {
                    prefs.edit()
                        .putInt("goals_annual_current", call.argument<Int>("annualCurrent") ?: 0)
                        .putInt("goals_annual_target", call.argument<Int>("annualTarget") ?: 0)
                        .putInt("goals_weekly_current", call.argument<Int>("weeklyCurrent") ?: 0)
                        .putInt("goals_weekly_target", call.argument<Int>("weeklyTarget") ?: 0)
                        .putString("goals_label", call.argument<String>("label") ?: "Reading goals")
                        .apply()
                    BooklynnWidgetData.refresh(this, ReadingGoalsWidgetProvider::class.java)
                    result.success(null)
                }
                "audioMetadata" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(null)
                    } else backgroundExecutor.execute {
                        val retriever = android.media.MediaMetadataRetriever()
                        val metadata = runCatching {
                            if (path.startsWith("content://")) retriever.setDataSource(this, Uri.parse(path))
                            else retriever.setDataSource(path)
                            mapOf(
                                "title" to retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_TITLE),
                                "artist" to retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_ARTIST),
                                "albumArtist" to retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST),
                                "album" to retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_ALBUM),
                                "duration" to retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull(),
                                "picture" to retriever.embeddedPicture?.takeIf { it.size <= 8 * 1024 * 1024 }
                            )
                        }.getOrNull()
                        runCatching { retriever.release() }
                        runOnUiThread { result.success(metadata) }
                    }
                }
                "updateCatalog" -> {
                    prefs.edit().putString("pdf_catalog", call.argument<String>("pdfs") ?: "[]")
                        .putString("listening_catalog", call.argument<String>("listening") ?: "[]").apply()
                    BooklynnWidgetData.refresh(this, PdfReaderWidgetProvider::class.java)
                    LauncherAudioCommands.refreshViews(this)
                    result.success(null)
                }
                "refreshPdf" -> {
                    BooklynnWidgetData.refresh(this, PdfReaderWidgetProvider::class.java)
                    result.success(null)
                }
                "widgetRecordings" -> {
                    val owner = BooklynnWidgetData.accountId(this)
                    val filtered = org.json.JSONArray()
                    if (!owner.isNullOrBlank()) {
                        try {
                            val entries = org.json.JSONArray(prefs.getString("widget_recordings", "[]") ?: "[]")
                            for (index in 0 until entries.length()) {
                                val entry = entries.optJSONObject(index) ?: continue
                                if (entry.optString("accountId") == owner) filtered.put(entry)
                            }
                        } catch (_: org.json.JSONException) {
                            // Never expose malformed or unowned legacy recordings.
                        }
                    }
                    result.success(filtered.toString())
                }
                "latestTranscript" -> {
                    prefs.edit()
                        .putString("latest_transcript", call.argument<String>("text").orEmpty().takeLast(1200))
                        .putBoolean("widget_hide_transcript_previews", call.argument<Boolean>("hidePreviews") ?: false)
                        .putString("widget_account_id", BooklynnWidgetData.accountId(this).orEmpty())
                        .apply()
                    BooklynnWidgetData.refresh(this, TranscriptWidgetProvider::class.java)
                    result.success(null)
                }
                "takeRoute" -> {
                    val route = intent.getStringExtra("booklynn_widget_route")
                    intent.removeExtra("booklynn_widget_route")
                    result.success(route)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reading_sanctuary/voiceover")
            .setMethodCallHandler(voiceover::handle)
        val platformChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "reading_sanctuary/reader_platform"
        )
        readerPlatformChannel = platformChannel
        platformChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setVolumeFlipEnabled" -> {
                    volumeFlipEnabled = call.argument<Boolean>("enabled") == true
                    result.success(true)
                }
                "setImmersiveReader" -> {
                    if (android.os.Build.VERSION.SDK_INT < 30) {
                        result.notImplemented()
                    } else {
                        val enabled = call.argument<Boolean>("enabled") == true
                        val controller = window.insetsController
                        if (controller == null) {
                            result.notImplemented()
                        } else {
                            val bars = android.view.WindowInsets.Type.systemBars()
                            controller.systemBarsBehavior = if (enabled) {
                                android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                            } else {
                                android.view.WindowInsetsController.BEHAVIOR_DEFAULT
                            }
                            if (enabled) controller.hide(bars) else controller.show(bars)
                            result.success(true)
                        }
                    }
                }
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") == true
                    mainHandler.post {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "setScreenBrightness" -> {
                    val value = (call.argument<Double>("brightness") ?: -1.0).toFloat()
                    mainHandler.post {
                        val lp = window.attributes
                        lp.screenBrightness = if (value < 0f) {
                            WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        } else {
                            value.coerceIn(0.05f, 1.0f)
                        }
                        window.attributes = lp
                    }
                    result.success(true)
                }
                "shareBookFile" -> handleShareBookFile(call, result)
                "openBookInNewWindow" -> handleOpenBookInNewWindow(call, result)
                else -> result.notImplemented()
            }
        }
        BookScanJob.updateSchedule(this)
        val speechChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "reading_sanctuary/reader_speech"
        )
        ReaderSpeechService.sendAction = { action -> speechChannel.invokeMethod("transport", action) }
        speechChannel.setMethodCallHandler { call, result ->
            val intent = Intent(this, ReaderSpeechService::class.java)
            when (call.method) {
                "update" -> {
                    val playing = call.argument<Boolean>("playing") == true
                    intent.setAction(ReaderSpeechService.UPDATE)
                        .putExtra("playing", playing)
                        .putExtra("title", call.argument<String>("title"))
                        .putExtra("source", call.argument<String>("source"))
                        .putExtra("subtitle", call.argument<String>("subtitle"))
                        .putExtra("artwork", call.argument<String>("artwork"))
                        .putExtra("position", (call.argument<Number>("position")?.toLong() ?: 0L))
                        .putExtra("duration", (call.argument<Number>("duration")?.toLong() ?: 0L))
                    try {
                        if (playing && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    } catch (e: IllegalStateException) {
                        result.error("BACKGROUND_START", e.message, null)
                    }
                }
                "dictateQuestion" -> {
                    if (pendingDictation != null) {
                        result.error("DICTATION_BUSY", "Speech recognition is already open.", null)
                    } else {
                        val intent = Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(android.speech.RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                            .putExtra(android.speech.RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                        try {
                            pendingDictation = result
                            startActivityForResult(intent, 4245)
                        } catch (error: android.content.ActivityNotFoundException) {
                            pendingDictation = null
                            result.error("DICTATION_UNAVAILABLE", error.message, null)
                        }
                    }
                }
                "identifySpeechLanguage" -> {
                    val sample = call.argument<String>("text").orEmpty().take(3000)
                    val identifier = com.google.mlkit.nl.languageid.LanguageIdentification.getClient(
                        com.google.mlkit.nl.languageid.LanguageIdentificationOptions.Builder()
                            .setConfidenceThreshold(0.85f).build()
                    )
                    identifier.identifyLanguage(sample).addOnCompleteListener { task ->
                        identifier.close()
                        result.success(if (task.isSuccessful) task.result.takeUnless { it == "und" } else null)
                    }
                }
                "takeSpinePhoto" -> openOcrImage(true, result, returnPhoto = true)
                "recognizeImage" -> openOcrImage(call.argument<Boolean>("camera") == true, result)
                "installVoiceData" -> {
                    val engine = call.argument<String>("engine")
                    val installer = Intent(android.speech.tts.TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)
                    if (!engine.isNullOrBlank()) installer.setPackage(engine)
                    try {
                        startActivity(installer)
                        result.success(true)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                "openSpeechSettings" -> {
                    try {
                        startActivity(Intent("com.android.settings.TTS_SETTINGS"))
                        result.success(true)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                "stop" -> {
                    stopService(intent)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "startFolderImportService" -> {
                        try {
                            androidx.core.content.ContextCompat.startForegroundService(
                                this, Intent(this, FolderImportService::class.java)
                            )
                            result.success(true)
                        } catch (e: IllegalStateException) {
                            result.success(false)
                        } catch (e: SecurityException) {
                            result.success(false)
                        }
                    }
                    "stopFolderImportService" -> {
                        stopService(Intent(this, FolderImportService::class.java))
                        result.success(null)
                    }
                    "openDocumentTree" -> handleOpenDocumentTree(call, result)
                    "getStorageVolumes" -> handleGetStorageVolumes(result)
                    "getSystemFonts" -> handleGetSystemFonts(result)
                    "lookupDictionary" -> handleProcessTextLookup(call, result, isTranslation = false)
                    "translateText" -> handleProcessTextLookup(call, result, isTranslation = true)
                    "getPersistedUriPermissions" -> handleGetPersistedUriPermissions(result)
                    "isUriPermissionGranted" -> handleIsUriPermissionGranted(call, result)
                    "releasePersistableUriPermission" -> handleReleasePersistableUriPermission(call, result)
                    "listFiles" -> handleListFiles(call, result)
                    "readFileHeader" -> handleReadFileHeader(call, result)
                    "computeDocumentSha256" -> handleComputeDocumentSha256(call, result)
                    "readDocumentBytes" -> handleReadDocumentBytes(call, result)
                    "openDocumentStream" -> handleOpenDocumentStream(call, result)
                    "readDocumentStreamChunk" -> handleReadDocumentStreamChunk(call, result)
                    "closeDocumentStream" -> handleCloseDocumentStream(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleOpenDocumentTree(call: MethodCall, result: MethodChannel.Result) {
        if (pendingFolderPickerResult != null) {
            result.error("BUSY", "Another folder picker session is already active", null)
            return
        }

        val preferRemovable = call.argument<Boolean>("preferRemovable") == true
        pendingFolderPickerResult = result
        try {
            var intent: Intent? = null
            if (preferRemovable && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val storageManager = getSystemService(Context.STORAGE_SERVICE) as? StorageManager
                val removableVolume = storageManager?.storageVolumes?.firstOrNull {
                    it.isRemovable && it.state == Environment.MEDIA_MOUNTED
                }
                intent = removableVolume?.createOpenDocumentTreeIntent()
            }
            val launchIntent = (intent ?: Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                )
            }
            startActivityForResult(launchIntent, REQUEST_CODE_OPEN_DOCUMENT_TREE)
        } catch (e: Exception) {
            pendingFolderPickerResult = null
            result.error("SAF_ERROR", "Could not launch folder picker: ${e.message}", null)
        }
    }

    private fun handleGetStorageVolumes(result: MethodChannel.Result) {
        try {
            val volumes = mutableListOf<Map<String, Any?>>()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val storageManager = getSystemService(Context.STORAGE_SERVICE) as? StorageManager
                val list = storageManager?.storageVolumes ?: emptyList()
                for (vol in list) {
                    if (vol.state != Environment.MEDIA_MOUNTED && vol.state != Environment.MEDIA_MOUNTED_READ_ONLY) {
                        continue
                    }
                    val path = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        vol.directory?.absolutePath
                    } else {
                        null
                    }
                    volumes.add(
                        mapOf(
                            "label" to vol.getDescription(this),
                            "isRemovable" to vol.isRemovable,
                            "isPrimary" to vol.isPrimary,
                            "path" to path,
                            "uuid" to vol.uuid
                        )
                    )
                }
            }
            if (volumes.isEmpty()) {
                val dirs = getExternalFilesDirs(null)
                dirs.forEachIndexed { idx, dir ->
                    if (dir != null) {
                        volumes.add(
                            mapOf(
                                "label" to if (idx == 0) "Internal Storage" else "External Storage $idx",
                                "isRemovable" to (idx > 0),
                                "isPrimary" to (idx == 0),
                                "path" to dir.absolutePath,
                                "uuid" to null
                            )
                        )
                    }
                }
            }
            result.success(volumes)
        } catch (e: Exception) {
            result.error("STORAGE_ERROR", e.message, null)
        }
    }

    private fun handleGetSystemFonts(result: MethodChannel.Result) {
        backgroundExecutor.execute {
            try {
                val fontDirs = listOf(File("/system/fonts"), File("/product/fonts"))
                val families = linkedSetOf("sans-serif", "serif", "monospace")
                for (dir in fontDirs) {
                    if (!dir.exists() || !dir.isDirectory) continue
                    val files = dir.listFiles() ?: continue
                    for (f in files) {
                        val name = f.name
                        if (!name.endsWith(".ttf", true) && !name.endsWith(".otf", true)) continue
                        val base = name.substringBeforeLast('.')
                            .replace(Regex("-(Regular|Bold|Italic|Medium|Light|Thin|Black|SemiBold|ExtraBold|Condensed|VF)$", RegexOption.IGNORE_CASE), "")
                            .replace(Regex("([a-z])([A-Z])"), "$1 $2")
                            .trim()
                        if (base.isNotEmpty() && !base.contains("Emoji", true)) {
                            families.add(base)
                        }
                    }
                }
                val sorted = families.toList().sortedWith(String.CASE_INSENSITIVE_ORDER)
                mainHandler.post { result.success(sorted) }
            } catch (e: Exception) {
                mainHandler.post { result.success(listOf("sans-serif", "serif", "monospace")) }
            }
        }
    }

    private fun handleProcessTextLookup(
        call: MethodCall,
        result: MethodChannel.Result,
        isTranslation: Boolean
    ) {
        val text = (call.argument<String>("text") ?: call.argument<String>("word") ?: "").trim()
        if (text.isEmpty()) {
            result.success(mapOf("launched" to false))
            return
        }
        try {
            val pm = packageManager
            val processIntent = Intent(Intent.ACTION_PROCESS_TEXT).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_PROCESS_TEXT, text)
                putExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, true)
            }
            val matches = pm.queryIntentActivities(processIntent, 0)
                .filter { it.activityInfo.packageName != packageName }

            val target = if (isTranslation) {
                matches.firstOrNull {
                    it.activityInfo.packageName.contains("translate", ignoreCase = true) ||
                        it.loadLabel(pm).toString().contains("translate", ignoreCase = true)
                }
            } else {
                matches.firstOrNull {
                    val pkg = it.activityInfo.packageName.lowercase(Locale.ROOT)
                    val lbl = it.loadLabel(pm).toString().lowercase(Locale.ROOT)
                    pkg.contains("dict") || pkg.contains("goldendict") || pkg.contains("colordict") ||
                        lbl.contains("dict") || lbl.contains("define")
                } ?: matches.firstOrNull()
            }

            if (target != null) {
                val targetedIntent = Intent(processIntent).apply {
                    setClassName(target.activityInfo.packageName, target.activityInfo.name)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(targetedIntent)
                result.success(
                    mapOf(
                        "launched" to true,
                        "app" to target.loadLabel(pm).toString()
                    )
                )
                return
            }

            if (!isTranslation) {
                val defineIntent = Intent("colordict.intent.action.SEARCH").apply {
                    putExtra("EXTRA_QUERY", text)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (pm.queryIntentActivities(defineIntent, 0).isNotEmpty()) {
                    startActivity(defineIntent)
                    result.success(mapOf("launched" to true, "app" to "Dictionary"))
                    return
                }
            }

            result.success(mapOf("launched" to false))
        } catch (_: Exception) {
            result.success(mapOf("launched" to false))
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == 4245) {
            val result = pendingDictation
            pendingDictation = null
            val question = if (resultCode == Activity.RESULT_OK) {
                data?.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
            } else null
            result?.success(question)
            return
        }

        if (requestCode == 4243 || requestCode == 4244) {
            finishOcrImage(resultCode, data)
            return
        }

        if (requestCode == REQUEST_CODE_OPEN_DOCUMENT_TREE) {
            val result = pendingFolderPickerResult ?: return
            pendingFolderPickerResult = null

            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val treeUri: Uri = data.data!!

                try {
                    // Take persistable permission that survives application restarts
                    val takeFlags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                    contentResolver.takePersistableUriPermission(treeUri, takeFlags)
                    BookScanJob.updateSchedule(this)

                    val folderName = getDocumentDisplayName(treeUri) ?: getFallbackFolderName(treeUri)

                    result.success(
                        mapOf(
                            "uri" to treeUri.toString(),
                            "name" to folderName,
                            "isPersisted" to true
                        )
                    )
                } catch (e: Exception) {
                    result.error("PERMISSION_ERROR", "Failed to persist folder permission: ${e.message}", null)
                }
            } else {
                // User cancelled folder selection
                result.success(null)
            }
        }
    }

    private fun openOcrImage(camera: Boolean, result: MethodChannel.Result, returnPhoto: Boolean = false) {
        if (pendingOcr != null) {
            result.error("OCR_BUSY", "Image recognition is already running.", null)
            return
        }
        pendingOcr = result
        captureSpine = returnPhoto
        try {
            val intent = if (camera) {
                val directory = java.io.File(cacheDir, "reader_capture").apply { mkdirs() }
                val file = java.io.File.createTempFile("page-", ".jpg", directory)
                captureFile = file
                val uri = androidx.core.content.FileProvider.getUriForFile(
                    this, "$packageName.reader_capture", file
                )
                Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE).apply {
                    putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                    clipData = android.content.ClipData.newRawUri("Page photo", uri)
                    addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            } else {
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/*"
                }
            }
            startActivityForResult(intent, if (camera) 4243 else 4244)
        } catch (error: Exception) {
            captureFile?.delete()
            captureFile = null
            pendingOcr = null
            result.error("IMAGE_OPEN", error.localizedMessage, null)
        }
    }

    private fun finishOcrImage(resultCode: Int, data: Intent?) {
        val result = pendingOcr ?: return
        val returnPhoto = captureSpine
        captureSpine = false
        val photo = captureFile
        captureFile = null
        val uri = photo?.let(Uri::fromFile) ?: data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            photo?.delete()
            pendingOcr = null
            result.success(null)
            return
        }
        backgroundExecutor.execute {
            try {
                if (returnPhoto) {
                    checkNotNull(photo)
                    check(photo.length() in 1..32L * 1024 * 1024) { "Photo is empty or exceeds 32 MB." }
                    val bytes = photo.readBytes()
                    photo.delete()
                    runOnUiThread {
                        pendingOcr = null
                        result.success(bytes)
                    }
                    return@execute
                }
                val image = com.google.mlkit.vision.common.InputImage.fromFilePath(this, uri)
                val recognizer = com.google.mlkit.vision.text.TextRecognition.getClient(
                    com.google.mlkit.vision.text.latin.TextRecognizerOptions.DEFAULT_OPTIONS
                )
                recognizer.process(image).addOnCompleteListener { task ->
                    recognizer.close()
                    photo?.delete()
                    pendingOcr = null
                    if (task.isSuccessful) {
                        result.success(task.result.text)
                    } else {
                        result.error("OCR_FAILED", task.exception?.localizedMessage, null)
                    }
                }
            } catch (error: Exception) {
                photo?.delete()
                mainHandler.post {
                    pendingOcr = null
                    result.error("OCR_FAILED", error.localizedMessage, null)
                }
            }
        }
    }

    private fun handleGetPersistedUriPermissions(result: MethodChannel.Result) {
        try {
            val permissions = contentResolver.persistedUriPermissions
            val list = mutableListOf<Map<String, Any>>()

            for (p in permissions) {
                if (p.isReadPermission) {
                    val uri = p.uri
                    val name = getDocumentDisplayName(uri) ?: getFallbackFolderName(uri)
                    list.add(
                        mapOf(
                            "uri" to uri.toString(),
                            "name" to name,
                            "persistedTime" to p.persistedTime
                        )
                    )
                }
            }
            result.success(list)
        } catch (e: Exception) {
            result.error("SAF_ERROR", "Failed to query persisted permissions: ${e.message}", null)
        }
    }

    private fun handleIsUriPermissionGranted(call: MethodCall, result: MethodChannel.Result) {
        val uriStr = call.argument<String>("uri")
        if (uriStr.isNullOrBlank()) {
            result.success(false)
            return
        }

        try {
            val targetUri = Uri.parse(uriStr)
            val permissions = contentResolver.persistedUriPermissions
            val hasPersisted = permissions.any { it.isReadPermission && it.uri == targetUri }

            if (!hasPersisted) {
                result.success(false)
                return
            }

            // Verify live access with a lightweight query to detect revoked permissions
            val docId = DocumentsContract.getTreeDocumentId(targetUri)
            val docUri = DocumentsContract.buildDocumentUriUsingTree(targetUri, docId)
            contentResolver.query(
                docUri,
                arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID),
                null,
                null,
                null
            )?.use { cursor ->
                result.success(cursor.moveToFirst())
            } ?: result.success(false)

        } catch (e: SecurityException) {
            result.success(false)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    private fun handleReleasePersistableUriPermission(call: MethodCall, result: MethodChannel.Result) {
        val uriStr = call.argument<String>("uri")
        if (uriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "URI is required", null)
            return
        }

        try {
            val uriObj = Uri.parse(uriStr)
            contentResolver.releasePersistableUriPermission(
                uriObj,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
            BookScanJob.removeSnapshot(this, uriObj)
            BookScanJob.updateSchedule(this)
            result.success(true)
        } catch (e: Exception) {
            result.error("SAF_ERROR", "Failed to release permission: ${e.message}", null)
        }
    }

    private fun handleListFiles(call: MethodCall, result: MethodChannel.Result) {
        val treeUriStr = call.argument<String>("uri")
        val rawExtensions = call.argument<List<String>>("extensions") ?: SafBookFiles.extensions.toList()
        val useBackgroundSnapshot = call.argument<Boolean>("useBackgroundSnapshot") == true
        val includeHidden = call.argument<Boolean>("includeHidden") == true

        if (treeUriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "Tree URI is required", null)
            return
        }

        val extensions = rawExtensions.map { it.lowercase(Locale.ROOT).removePrefix(".") }.toSet()

        backgroundExecutor.execute {
            try {
                val treeUri = Uri.parse(treeUriStr)
                /*
                // removed duplicate snapshot check
                } else null
                */
                val fileList = if (useBackgroundSnapshot && !includeHidden) {
                    BookScanJob.readSnapshot(this, treeUri, extensions)
                } else null
                val files = fileList ?: SafBookFiles.list(
                    contentResolver,
                    treeUri,
                    extensions,
                    includeHidden = includeHidden
                )
                mainHandler.post { result.success(files) }

            } catch (e: Exception) {
                mainHandler.post {
                    result.error("SCAN_ERROR", "Failed scanning tree: ${e.message}", null)
                }
            }
        }
    }

    private fun handleReadFileHeader(call: MethodCall, result: MethodChannel.Result) {
        val docUriStr = call.argument<String>("uri")
        val maxBytes = call.argument<Int>("maxBytes") ?: 12

        if (docUriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "URI is required", null)
            return
        }

        backgroundExecutor.execute {
            try {
                val docUri = Uri.parse(docUriStr)
                contentResolver.openInputStream(docUri)?.use { input ->
                    val buffer = ByteArray(maxBytes)
                    val read = input.read(buffer)
                    if (read > 0) {
                        val finalBytes = if (read == maxBytes) buffer else buffer.copyOf(read)
                        mainHandler.post { result.success(finalBytes) }
                    } else {
                        mainHandler.post { result.success(ByteArray(0)) }
                    }
                } ?: mainHandler.post { result.error("READ_ERROR", "Could not open stream", null) }
            } catch (e: Exception) {
                mainHandler.post { result.error("READ_ERROR", e.message, null) }
            }
        }
    }

    private fun handleComputeDocumentSha256(call: MethodCall, result: MethodChannel.Result) {
        val docUriStr = call.argument<String>("uri")
        if (docUriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "URI is required", null)
            return
        }

        backgroundExecutor.execute {
            try {
                val docUri = Uri.parse(docUriStr)
                val digest = MessageDigest.getInstance("SHA-256")
                checkNotNull(contentResolver.openInputStream(docUri)) { "Document unavailable" }.use { input ->
                    val buffer = ByteArray(65536) // 64 KB chunks
                    var bytesRead: Int
                    while (input.read(buffer).also { bytesRead = it } != -1) {
                        digest.update(buffer, 0, bytesRead)
                    }
                }
                val hashBytes = digest.digest()
                val hexString = hashBytes.joinToString("") { "%02x".format(it) }
                mainHandler.post { result.success(hexString) }
            } catch (e: Exception) {
                mainHandler.post { result.error("HASH_ERROR", e.message, null) }
            }
        }
    }

    private fun handleReadDocumentBytes(call: MethodCall, result: MethodChannel.Result) {
        val docUriStr = call.argument<String>("uri")
        val offset = (call.argument<Number>("offset"))?.toLong() ?: 0L
        val length = call.argument<Int>("length") ?: 65536

        if (docUriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "URI is required", null)
            return
        }

        backgroundExecutor.execute {
            try {
                val docUri = Uri.parse(docUriStr)
                contentResolver.openInputStream(docUri)?.use { input ->
                    if (offset > 0) {
                        var skipped = 0L
                        while (skipped < offset) {
                            val s = input.skip(offset - skipped)
                            if (s <= 0) break
                            skipped += s
                        }
                    }
                    val buffer = ByteArray(length)
                    val read = input.read(buffer)
                    if (read > 0) {
                        val finalBytes = if (read == length) buffer else buffer.copyOf(read)
                        mainHandler.post { result.success(finalBytes) }
                    } else {
                        mainHandler.post { result.success(ByteArray(0)) }
                    }
                } ?: mainHandler.post { result.error("READ_ERROR", "Could not open stream", null) }
            } catch (e: Exception) {
                mainHandler.post { result.error("READ_ERROR", e.message, null) }
            }
        }
    }

    private fun handleOpenDocumentStream(call: MethodCall, result: MethodChannel.Result) {
        val uriStr = call.argument<String>("uri")
        if (uriStr.isNullOrBlank()) {
            result.error("INVALID_ARG", "URI is required", null)
            return
        }

        backgroundExecutor.execute {
            try {
                val docUri = Uri.parse(uriStr)
                val input = contentResolver.openInputStream(docUri)
                if (input == null) {
                    mainHandler.post { result.error("OPEN_FAILED", "Could not open InputStream for $uriStr", null) }
                    return@execute
                }
                val sessionId = UUID.randomUUID().toString()
                activeStreamSessions[sessionId] = input
                mainHandler.post { result.success(sessionId) }
            } catch (e: Exception) {
                mainHandler.post { result.error("OPEN_FAILED", e.message, null) }
            }
        }
    }

    private fun handleReadDocumentStreamChunk(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        val length = call.argument<Int>("length") ?: 65536
        if (sessionId.isNullOrBlank()) {
            result.error("INVALID_ARG", "sessionId is required", null)
            return
        }

        val input = activeStreamSessions[sessionId]
        if (input == null) {
            result.error("SESSION_NOT_FOUND", "Stream session does not exist or has already been closed", null)
            return
        }

        backgroundExecutor.execute {
            try {
                val buffer = ByteArray(length)
                val bytesRead = input.read(buffer)
                if (bytesRead > 0) {
                    val finalBytes = if (bytesRead == length) buffer else buffer.copyOf(bytesRead)
                    mainHandler.post { result.success(finalBytes) }
                } else {
                    // EOF reached: safely close stream and remove session
                    try {
                        input.close()
                    } catch (_: Exception) {}
                    activeStreamSessions.remove(sessionId)
                    mainHandler.post { result.success(ByteArray(0)) }
                }
            } catch (e: Exception) {
                try {
                    input.close()
                } catch (_: Exception) {}
                activeStreamSessions.remove(sessionId)
                mainHandler.post { result.error("READ_ERROR", e.message, null) }
            }
        }
    }

    private fun handleCloseDocumentStream(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (sessionId.isNullOrBlank()) {
            result.success(true)
            return
        }

        val input = activeStreamSessions.remove(sessionId)
        if (input != null) {
            backgroundExecutor.execute {
                try {
                    input.close()
                } catch (_: Exception) {}
                mainHandler.post { result.success(true) }
            }
        } else {
            result.success(true)
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (volumeFlipEnabled && (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP)) {
            val direction = if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) "next" else "prev"
            readerPlatformChannel?.invokeMethod("onVolumeKey", direction)
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun handleShareBookFile(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        val bytes = call.argument<ByteArray>("bytes")
        val fileName = call.argument<String>("fileName") ?: "book.pdf"
        val title = call.argument<String>("title") ?: "Booklynn Book"

        backgroundExecutor.execute {
            try {
                val shareDir = File(cacheDir, "shared_books").apply { mkdirs() }
                val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                val targetFile = File(shareDir, safeName)

                if (!filePath.isNullOrBlank() && File(filePath).exists()) {
                    File(filePath).copyTo(targetFile, overwrite = true)
                } else if (bytes != null && bytes.isNotEmpty()) {
                    targetFile.writeBytes(bytes)
                } else {
                    mainHandler.post {
                        val textIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, title)
                            putExtra(Intent.EXTRA_TEXT, "Reading \"$title\" in Booklynn")
                        }
                        startActivity(Intent.createChooser(textIntent, "Share $title"))
                        result.success(true)
                    }
                    return@execute
                }

                val uri = FileProvider.getUriForFile(
                    this,
                    "${packageName}.reader_capture",
                    targetFile
                )
                val mimeType = when (targetFile.extension.lowercase(Locale.ROOT)) {
                    "pdf" -> "application/pdf"
                    "epub" -> "application/epub+zip"
                    "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                    "txt" -> "text/plain"
                    else -> "*/*"
                }
                mainHandler.post {
                    val shareIntent = Intent(Intent.ACTION_SEND).apply {
                        type = mimeType
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_SUBJECT, title)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(shareIntent, "Share $title"))
                    result.success(true)
                }
            } catch (e: Exception) {
                mainHandler.post { result.error("SHARE_ERROR", e.message, null) }
            }
        }
    }

    private fun handleOpenBookInNewWindow(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bookId = call.argument<String>("bookId") ?: ""
            val fileId = call.argument<String>("fileId") ?: ""
            val bookTitle = call.argument<String>("bookTitle") ?: "Book Reader"
            val fileFormat = call.argument<String>("fileFormat") ?: "PDF"
            val route = "/reader/$bookId/$fileId?title=${Uri.encode(bookTitle)}&format=${Uri.encode(fileFormat)}"

            val launchIntent = Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("readingsanctuary://open$route")
                putExtra("route", route)
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_DOCUMENT or
                    Intent.FLAG_ACTIVITY_MULTIPLE_TASK or
                    Intent.FLAG_ACTIVITY_NEW_TASK
                )
            }
            startActivity(launchIntent)
            result.success(true)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    private fun enqueueExternalFile(incoming: Intent?) {
        if (incoming?.action != Intent.ACTION_VIEW) return
        val uri = incoming.data ?: return
        if (uri.scheme != "content" && uri.scheme != "file") return
        pendingFileOpens.addLast(Intent(incoming))
        // Preserve the original URI grant while consuming the launch only once.
        incoming.action = null
    }

    private fun describeExternalFile(incoming: Intent): Map<String, Any> {
        val uri = requireNotNull(incoming.data)
        var name = uri.lastPathSegment?.substringAfterLast('/') ?: "Attachment"
        var size = -1L
        if (uri.scheme == "content") {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null, null, null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameColumn = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeColumn = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameColumn >= 0) name = cursor.getString(nameColumn) ?: name
                    if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) size = cursor.getLong(sizeColumn)
                }
            }
        } else {
            size = File(requireNotNull(uri.path)).length()
        }
        val suffix = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        val extension = when {
            suffix in setOf("pdf", "epub", "mp3", "m4a", "m4b") -> suffix
            else -> when (incoming.type?.lowercase(Locale.ROOT)) {
                "application/pdf" -> "pdf"
                "application/epub+zip" -> "epub"
                "audio/mpeg", "audio/mp3", "audio/x-mp3" -> "mp3"
                "audio/mp4", "audio/m4a", "audio/x-m4a" -> "m4a"
                "audio/m4b", "audio/x-m4b" -> "m4b"
                else -> throw IllegalArgumentException("Unsupported attachment")
            }
        }
        if (suffix != extension) name = "$name.$extension"
        return mapOf(
            "path" to (if (uri.scheme == "file") requireNotNull(uri.path) else uri.toString()),
            "name" to name,
            "extension" to extension,
            "size" to size
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(BooklynnNotifications.extraRoute)?.takeIf { it.isNotBlank() }?.let { pendingNotificationOwner = intent.getStringExtra("booklynnNotificationOwner"); pendingNotificationRoute = it }
        if (intent.action == Intent.ACTION_VIEW) {
            enqueueExternalFile(this.intent)
            enqueueExternalFile(intent)
            launcherWidgetChannel?.invokeMethod("externalFileAvailable", null)
        }
        if (intent.action == "com.example.reading_sanctuary_app.OPEN_WIDGET_AUDIOBOOK") {
            setIntent(intent)
            launcherWidgetChannel?.invokeMethod("widgetRouteAvailable", null)
        }
    }

    override fun onDestroy() {
        backgroundExecutor.shutdown()
        voiceRecorder?.close()
        voiceover.close()
        super.onDestroy()
        for ((_, stream) in activeStreamSessions) {
            try {
                stream.close()
            } catch (_: Exception) {}
        }
        activeStreamSessions.clear()
    }

    private fun getDocumentDisplayName(uri: Uri): String? {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(uri)
            val docUri = DocumentsContract.buildDocumentUriUsingTree(uri, docId)
            contentResolver.query(
                docUri,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else null
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun getFallbackFolderName(uri: Uri): String {
        val path = uri.lastPathSegment ?: return "Folder"
        val parts = path.split(":")
        return if (parts.size > 1 && parts[1].isNotBlank()) {
            parts[1].substringAfterLast('/')
        } else {
            parts.lastOrNull() ?: "Folder"
        }
    }
}
